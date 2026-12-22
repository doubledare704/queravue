#include "image_clipboard.h"

#include <flutter/standard_method_codec.h>
#include <wincodec.h>
#include <wrl/client.h>

#include <cstdint>
#include <cstring>
#include <vector>

namespace {

using Microsoft::WRL::ComPtr;

constexpr UINT kMaxPixels = 1u << 26;

struct BgraImage {
  UINT width = 0;
  UINT height = 0;
  std::vector<uint8_t> top_down_straight_alpha;
};

bool DecodePng(const std::vector<uint8_t>& png, BgraImage* out) {
  ComPtr<IWICImagingFactory> factory;
  if (FAILED(CoCreateInstance(CLSID_WICImagingFactory, nullptr,
                              CLSCTX_INPROC_SERVER,
                              IID_PPV_ARGS(&factory)))) {
    return false;
  }
  ComPtr<IWICStream> stream;
  if (FAILED(factory->CreateStream(&stream)) ||
      FAILED(stream->InitializeFromMemory(const_cast<BYTE*>(png.data()),
                                          static_cast<DWORD>(png.size())))) {
    return false;
  }
  ComPtr<IWICBitmapDecoder> decoder;
  ComPtr<IWICBitmapFrameDecode> frame;
  if (FAILED(factory->CreateDecoderFromStream(
          stream.Get(), nullptr, WICDecodeMetadataCacheOnDemand, &decoder)) ||
      FAILED(decoder->GetFrame(0, &frame))) {
    return false;
  }
  ComPtr<IWICFormatConverter> converter;
  if (FAILED(factory->CreateFormatConverter(&converter)) ||
      FAILED(converter->Initialize(frame.Get(), GUID_WICPixelFormat32bppBGRA,
                                   WICBitmapDitherTypeNone, nullptr, 0.0,
                                   WICBitmapPaletteTypeCustom))) {
    return false;
  }
  UINT width = 0, height = 0;
  if (FAILED(converter->GetSize(&width, &height)) || width == 0 ||
      height == 0 || static_cast<uint64_t>(width) * height > kMaxPixels) {
    return false;
  }
  out->width = width;
  out->height = height;
  out->top_down_straight_alpha.resize(static_cast<size_t>(width) * height * 4);
  return SUCCEEDED(converter->CopyPixels(
      nullptr, width * 4, static_cast<UINT>(out->top_down_straight_alpha.size()),
      out->top_down_straight_alpha.data()));
}

HGLOBAL GlobalCopy(const void* head, size_t head_size, const void* body,
                   size_t body_size) {
  HGLOBAL memory = GlobalAlloc(GMEM_MOVEABLE, head_size + body_size);
  if (!memory) return nullptr;
  auto* dest = static_cast<uint8_t*>(GlobalLock(memory));
  if (!dest) {
    GlobalFree(memory);
    return nullptr;
  }
  if (head_size) std::memcpy(dest, head, head_size);
  std::memcpy(dest + head_size, body, body_size);
  GlobalUnlock(memory);
  return memory;
}

// DIBs are bottom-up unless the height is negative; many readers ignore that.
HGLOBAL BuildDibV5(const BgraImage& image) {
  BITMAPV5HEADER header = {};
  header.bV5Size = sizeof(header);
  header.bV5Width = static_cast<LONG>(image.width);
  header.bV5Height = static_cast<LONG>(image.height);
  header.bV5Planes = 1;
  header.bV5BitCount = 32;
  header.bV5Compression = BI_BITFIELDS;
  header.bV5SizeImage = static_cast<DWORD>(image.top_down_straight_alpha.size());
  header.bV5RedMask = 0x00FF0000;
  header.bV5GreenMask = 0x0000FF00;
  header.bV5BlueMask = 0x000000FF;
  header.bV5AlphaMask = 0xFF000000;
  header.bV5CSType = LCS_sRGB;
  header.bV5Intent = LCS_GM_IMAGES;

  std::vector<uint8_t> bottom_up(image.top_down_straight_alpha.size());
  const size_t stride = static_cast<size_t>(image.width) * 4;
  for (UINT row = 0; row < image.height; ++row) {
    std::memcpy(bottom_up.data() + row * stride,
                image.top_down_straight_alpha.data() +
                    (image.height - 1 - row) * stride,
                stride);
  }
  return GlobalCopy(&header, sizeof(header), bottom_up.data(),
                    bottom_up.size());
}

// Readers that take CF_DIB ignore alpha, so give them the image over white.
HGLOBAL BuildDibOverWhite(const BgraImage& image) {
  BITMAPINFOHEADER header = {};
  header.biSize = sizeof(header);
  header.biWidth = static_cast<LONG>(image.width);
  header.biHeight = static_cast<LONG>(image.height);
  header.biPlanes = 1;
  header.biBitCount = 32;
  header.biCompression = BI_RGB;
  header.biSizeImage = static_cast<DWORD>(image.top_down_straight_alpha.size());

  std::vector<uint8_t> bottom_up(image.top_down_straight_alpha.size());
  const size_t stride = static_cast<size_t>(image.width) * 4;
  for (UINT row = 0; row < image.height; ++row) {
    const uint8_t* source = image.top_down_straight_alpha.data() +
                            (image.height - 1 - row) * stride;
    uint8_t* dest = bottom_up.data() + row * stride;
    for (size_t x = 0; x < stride; x += 4) {
      const unsigned alpha = source[x + 3];
      for (int c = 0; c < 3; ++c) {
        dest[x + c] =
            static_cast<uint8_t>((source[x + c] * alpha + 255 * (255 - alpha) + 127) / 255);
      }
      dest[x + 3] = 255;
    }
  }
  return GlobalCopy(&header, sizeof(header), bottom_up.data(),
                    bottom_up.size());
}

bool OpenClipboardWithRetry(HWND owner) {
  for (int attempt = 0; attempt < 10; ++attempt) {
    if (OpenClipboard(owner)) return true;
    Sleep(20);
  }
  return false;
}

// SetClipboardData takes ownership of the memory only when it succeeds.
bool SetFormat(UINT format, HGLOBAL memory) {
  if (!memory) return false;
  if (SetClipboardData(format, memory)) return true;
  GlobalFree(memory);
  return false;
}

bool WritePng(HWND owner, const std::vector<uint8_t>& png) {
  BgraImage image;
  if (png.empty() || !DecodePng(png, &image)) return false;
  const UINT png_format = RegisterClipboardFormatW(L"PNG");
  HGLOBAL png_memory = GlobalCopy(nullptr, 0, png.data(), png.size());
  HGLOBAL dib_memory = BuildDibV5(image);
  HGLOBAL plain_dib_memory = BuildDibOverWhite(image);
  if (!png_format || !OpenClipboardWithRetry(owner)) {
    if (png_memory) GlobalFree(png_memory);
    if (dib_memory) GlobalFree(dib_memory);
    if (plain_dib_memory) GlobalFree(plain_dib_memory);
    return false;
  }
  // An owner is required: SetClipboardData fails after EmptyClipboard with none.
  bool stored = EmptyClipboard();
  if (stored) {
    const bool png_set = SetFormat(png_format, png_memory);
    const bool dib_set = SetFormat(CF_DIBV5, dib_memory);
    const bool plain_set = SetFormat(CF_DIB, plain_dib_memory);
    stored = png_set || dib_set || plain_set;
  } else {
    if (png_memory) GlobalFree(png_memory);
    if (dib_memory) GlobalFree(dib_memory);
    if (plain_dib_memory) GlobalFree(plain_dib_memory);
  }
  CloseClipboard();
  return stored;
}

}  // namespace

std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
RegisterImageClipboard(flutter::BinaryMessenger* messenger, HWND owner) {
  auto channel =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          messenger, "queravue/clipboard",
          &flutter::StandardMethodCodec::GetInstance());
  channel->SetMethodCallHandler(
      [owner](const flutter::MethodCall<flutter::EncodableValue>& call,
              std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                  result) {
        if (call.method_name() != "writePng") {
          result->NotImplemented();
          return;
        }
        const auto* png =
            call.arguments()
                ? std::get_if<std::vector<uint8_t>>(call.arguments())
                : nullptr;
        result->Success(flutter::EncodableValue(png && WritePng(owner, *png)));
      });
  return channel;
}
