#ifndef RUNNER_IMAGE_CLIPBOARD_H_
#define RUNNER_IMAGE_CLIPBOARD_H_

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>

#include <memory>

#include <windows.h>

std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
RegisterImageClipboard(flutter::BinaryMessenger* messenger, HWND owner);

#endif  // RUNNER_IMAGE_CLIPBOARD_H_
