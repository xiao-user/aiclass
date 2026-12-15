#define COBJMACROS
#define CINTERFACE
#define WIN32_LEAN_AND_MEAN

#include <fcntl.h>
#include <io.h>
#include <objbase.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <wincodec.h>
#include <windows.h>

typedef BOOL(WINAPI *SetProcessDpiAwarenessContextFn)(HANDLE);

static void enable_per_monitor_dpi(void) {
  HMODULE user32 = GetModuleHandleA("user32.dll");
  if (user32 != NULL) {
    SetProcessDpiAwarenessContextFn fn =
        (SetProcessDpiAwarenessContextFn)(void *)GetProcAddress(user32, "SetProcessDpiAwarenessContext");
    if (fn != NULL && fn((HANDLE)(INT_PTR)-4)) return;
  }
  SetProcessDPIAware();
}

static int encode_bgra_to_jpeg_stdout(const BYTE *pixels, UINT width, UINT height, UINT stride) {
  HRESULT hr = CoInitializeEx(NULL, COINIT_APARTMENTTHREADED);
  if (FAILED(hr) && hr != RPC_E_CHANGED_MODE) return 10;
  BOOL com_owned = SUCCEEDED(hr);

  IWICImagingFactory *factory = NULL;
  IStream *stream = NULL;
  IWICBitmapEncoder *encoder = NULL;
  IWICBitmapFrameEncode *frame = NULL;
  IPropertyBag2 *props = NULL;
  int rc = 11;

  hr = CoCreateInstance(&CLSID_WICImagingFactory, NULL, CLSCTX_INPROC_SERVER, &IID_IWICImagingFactory,
                        (void **)&factory);
  if (FAILED(hr) || factory == NULL) goto cleanup;

  hr = CreateStreamOnHGlobal(NULL, TRUE, &stream);
  if (FAILED(hr) || stream == NULL) goto cleanup;

  hr = IWICImagingFactory_CreateEncoder(factory, &GUID_ContainerFormatJpeg, NULL, &encoder);
  if (FAILED(hr) || encoder == NULL) goto cleanup;

  hr = IWICBitmapEncoder_Initialize(encoder, stream, WICBitmapEncoderNoCache);
  if (FAILED(hr)) goto cleanup;

  hr = IWICBitmapEncoder_CreateNewFrame(encoder, &frame, &props);
  if (FAILED(hr) || frame == NULL) goto cleanup;

  if (props != NULL) {
    PROPBAG2 option;
    VARIANT value;
    memset(&option, 0, sizeof(option));
    option.pstrName = L"ImageQuality";
    VariantInit(&value);
    value.vt = VT_R4;
    value.fltVal = 0.92f;
    IPropertyBag2_Write(props, 1, &option, &value);
  }

  hr = IWICBitmapFrameEncode_Initialize(frame, props);
  if (FAILED(hr)) goto cleanup;

  hr = IWICBitmapFrameEncode_SetSize(frame, width, height);
  if (FAILED(hr)) goto cleanup;

  WICPixelFormatGUID format = GUID_WICPixelFormat24bppBGR;
  hr = IWICBitmapFrameEncode_SetPixelFormat(frame, &format);
  if (FAILED(hr)) goto cleanup;

  if (IsEqualGUID(&format, &GUID_WICPixelFormat24bppBGR)) {
    size_t row_bytes = (size_t)width * 3u;
    size_t padded_stride = (row_bytes + 3u) & ~3u;
    BYTE *bgr = (BYTE *)malloc(padded_stride * height);
    if (bgr == NULL) goto cleanup;
    for (UINT y = 0; y < height; ++y) {
      const BYTE *src = pixels + (size_t)y * stride;
      BYTE *dst = bgr + (size_t)y * padded_stride;
      for (UINT x = 0; x < width; ++x) {
        dst[x * 3u + 0u] = src[x * 4u + 0u];
        dst[x * 3u + 1u] = src[x * 4u + 1u];
        dst[x * 3u + 2u] = src[x * 4u + 2u];
      }
    }
    hr = IWICBitmapFrameEncode_WritePixels(frame, height, (UINT)padded_stride, (UINT)(padded_stride * height), bgr);
    free(bgr);
  } else {
    hr = IWICBitmapFrameEncode_WritePixels(frame, height, stride, stride * height, (BYTE *)pixels);
  }
  if (FAILED(hr)) goto cleanup;

  hr = IWICBitmapFrameEncode_Commit(frame);
  if (FAILED(hr)) goto cleanup;

  hr = IWICBitmapEncoder_Commit(encoder);
  if (FAILED(hr)) goto cleanup;

  HGLOBAL hmem = NULL;
  hr = GetHGlobalFromStream(stream, &hmem);
  if (FAILED(hr) || hmem == NULL) goto cleanup;

  STATSTG st;
  memset(&st, 0, sizeof(st));
  hr = IStream_Stat(stream, &st, STATFLAG_NONAME);
  if (FAILED(hr) || st.cbSize.QuadPart == 0) goto cleanup;

  void *data = GlobalLock(hmem);
  if (data == NULL) goto cleanup;

  _setmode(_fileno(stdout), _O_BINARY);
  size_t total = (size_t)st.cbSize.QuadPart;
  size_t written = fwrite(data, 1, total, stdout);
  fflush(stdout);
  GlobalUnlock(hmem);
  rc = (written == total) ? 0 : 12;

cleanup:
  if (props != NULL) IPropertyBag2_Release(props);
  if (frame != NULL) IWICBitmapFrameEncode_Release(frame);
  if (encoder != NULL) IWICBitmapEncoder_Release(encoder);
  if (stream != NULL) IStream_Release(stream);
  if (factory != NULL) IWICImagingFactory_Release(factory);
  if (com_owned) CoUninitialize();
  return rc;
}

int main(int argc, char **argv) {
  if (argc >= 2 && strcmp(argv[1], "--self-test") == 0) {
    printf("ok\n");
    return 0;
  }
  if (argc != 6 || strcmp(argv[1], "frame") != 0) {
    fprintf(stderr, "usage: ScreenCapture.exe frame <x> <y> <width> <height>\n");
    return 2;
  }

  enable_per_monitor_dpi();

  int x = atoi(argv[2]);
  int y = atoi(argv[3]);
  int width = atoi(argv[4]);
  int height = atoi(argv[5]);
  if (width < 8 || height < 8 || width > 16384 || height > 16384) {
    fprintf(stderr, "invalid dimensions\n");
    return 3;
  }

  HDC screen_dc = GetDC(NULL);
  if (screen_dc == NULL) return 4;

  HDC mem_dc = CreateCompatibleDC(screen_dc);
  if (mem_dc == NULL) {
    ReleaseDC(NULL, screen_dc);
    return 5;
  }

  BITMAPINFO bmi;
  memset(&bmi, 0, sizeof(bmi));
  bmi.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
  bmi.bmiHeader.biWidth = width;
  bmi.bmiHeader.biHeight = -height;
  bmi.bmiHeader.biPlanes = 1;
  bmi.bmiHeader.biBitCount = 32;
  bmi.bmiHeader.biCompression = BI_RGB;

  void *bits = NULL;
  HBITMAP dib = CreateDIBSection(screen_dc, &bmi, DIB_RGB_COLORS, &bits, NULL, 0);
  if (dib == NULL || bits == NULL) {
    DeleteDC(mem_dc);
    ReleaseDC(NULL, screen_dc);
    return 6;
  }

  HGDIOBJ prev = SelectObject(mem_dc, dib);
  BOOL ok = BitBlt(mem_dc, 0, 0, width, height, screen_dc, x, y, SRCCOPY | CAPTUREBLT);
  SelectObject(mem_dc, prev);
  DeleteDC(mem_dc);
  ReleaseDC(NULL, screen_dc);

  if (!ok) {
    DeleteObject(dib);
    return 7;
  }

  int rc = encode_bgra_to_jpeg_stdout((const BYTE *)bits, (UINT)width, (UINT)height, (UINT)width * 4u);
  DeleteObject(dib);
  return rc;
}
