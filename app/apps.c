// Lists installed apps, as the Start menu does, with their icons. Windows only offers this through COM.
#include <windows.h>
#include <shobjidl.h>
#include <shlobj.h>
#include <stdlib.h>
#include <string.h>

#define ICON 32

typedef struct {
    wchar_t name[128];
    wchar_t id[512];
    UINT32 has_icon;
    UINT32 pad[63];
    BYTE icon[ICON * ICON * 4]; // straight RGBA
} App;                          // 5632 bytes, as app/apps.blood reads it

typedef struct { volatile LONG names, icons, done, pad; } Head;

static int by_name(const void *a, const void *b) {
    return CompareStringEx(LOCALE_NAME_USER_DEFAULT, LINGUISTIC_IGNORECASE, ((const App *)a)->name, -1, ((const App *)b)->name, -1, NULL, NULL, 0) - CSTR_EQUAL;
}

static UINT32 read_icon(IShellItem *item, BYTE *out) {
    IShellItemImageFactory *f = NULL;
    HBITMAP bmp = NULL;
    UINT32 ok = 0;
    if (FAILED(item->lpVtbl->QueryInterface(item, &IID_IShellItemImageFactory, (void **)&f))) return 0;
    SIZE size = { ICON, ICON };
    if (SUCCEEDED(f->lpVtbl->GetImage(f, size, SIIGBF_ICONONLY, &bmp)) && bmp) {
        BITMAPINFO bi = { .bmiHeader = { .biSize = sizeof(BITMAPINFOHEADER), .biWidth = ICON, .biHeight = -ICON, .biPlanes = 1, .biBitCount = 32, .biCompression = BI_RGB } };
        BITMAP info = { 0 };
        HDC dc = GetDC(NULL);
        if (GetObjectW(bmp, sizeof info, &info) && info.bmWidth == ICON && abs(info.bmHeight) == ICON && GetDIBits(dc, bmp, 0, ICON, out, &bi, DIB_RGB_COLORS) == ICON) {
            int clear = 1;
            for (int i = 3; i < ICON * ICON * 4; i += 4) if (out[i]) { clear = 0; break; }
            for (int i = 0; i < ICON * ICON * 4; i += 4) {
                UINT32 b = out[i], g = out[i + 1], r = out[i + 2], a = clear ? 255u : out[i + 3];
                if (a && a < 255) { r = r * 255 / a; g = g * 255 / a; b = b * 255 / a; }
                out[i] = (BYTE)(r > 255 ? 255 : r); out[i + 1] = (BYTE)(g > 255 ? 255 : g); out[i + 2] = (BYTE)(b > 255 ? 255 : b); out[i + 3] = (BYTE)a;
            }
            ok = 1;
        }
        ReleaseDC(NULL, dc);
        DeleteObject(bmp);
    }
    f->lpVtbl->Release(f);
    return ok;
}

// Fills `head`, then `cap` App records after it: all the names first, then the icons one by one.
int bloodbind_apps(Head *head, UINT32 cap) {
    App *apps = (App *)(head + 1);
    IShellItem *folder = NULL, *item = NULL;
    IEnumShellItems *all = NULL;
    LONG n = 0;
    HRESULT init = CoInitializeEx(NULL, COINIT_APARTMENTTHREADED);
    if (SUCCEEDED(SHGetKnownFolderItem(&FOLDERID_AppsFolder, KF_FLAG_DEFAULT, NULL, &IID_IShellItem, (void **)&folder))
        && SUCCEEDED(folder->lpVtbl->BindToHandler(folder, NULL, &BHID_EnumItems, &IID_IEnumShellItems, (void **)&all))) {
        while ((UINT32)n < cap && all->lpVtbl->Next(all, 1, &item, NULL) == S_OK) {
            wchar_t *name = NULL, *id = NULL;
            if (SUCCEEDED(item->lpVtbl->GetDisplayName(item, SIGDN_NORMALDISPLAY, &name)) && SUCCEEDED(item->lpVtbl->GetDisplayName(item, SIGDN_PARENTRELATIVEPARSING, &id))
                && name[0] && wcslen(name) < 128 && wcslen(id) < 512
                // Web links and uninstallers are listed too, but nobody wants those on a mouse button.
                && _wcsnicmp(id, L"http", 4) != 0 && _wcsnicmp(name, L"Uninstall ", 10) != 0) {
                wcscpy_s(apps[n].name, 128, name);
                wcscpy_s(apps[n].id, 512, id);
                n++;
            }
            CoTaskMemFree(name);
            CoTaskMemFree(id);
            item->lpVtbl->Release(item);
        }
    }
    qsort(apps, (size_t)n, sizeof(App), by_name);
    InterlockedExchange(&head->names, n);
    for (LONG i = 0; i < n; i++) {
        if (SUCCEEDED(SHCreateItemFromRelativeName(folder, apps[i].id, NULL, &IID_IShellItem, (void **)&item))) {
            apps[i].has_icon = read_icon(item, apps[i].icon);
            item->lpVtbl->Release(item);
        }
        InterlockedExchange(&head->icons, i + 1);
    }
    if (all) all->lpVtbl->Release(all);
    if (folder) folder->lpVtbl->Release(folder);
    if (SUCCEEDED(init)) CoUninitialize();
    InterlockedExchange(&head->done, 1);
    return (int)n;
}
