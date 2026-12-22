#include "image_clipboard.h"

#include <gdk-pixbuf/gdk-pixbuf.h>
#include <gtk/gtk.h>

static const int kMaxPixels = 1 << 26;

static void size_prepared_cb(GdkPixbufLoader* loader, gint width, gint height,
                             gpointer too_large) {
  if (static_cast<gint64>(width) * height > kMaxPixels) {
    *static_cast<gboolean*>(too_large) = TRUE;
    // Shrinks the allocation; the result is rejected below.
    gdk_pixbuf_loader_set_size(loader, 1, 1);
  }
}

static gboolean write_png(const guint8* png, gsize length) {
  if (length == 0) return FALSE;
  g_autoptr(GdkPixbufLoader) loader =
      gdk_pixbuf_loader_new_with_mime_type("image/png", nullptr);
  if (loader == nullptr) return FALSE;
  gboolean too_large = FALSE;
  g_signal_connect(loader, "size-prepared", G_CALLBACK(size_prepared_cb),
                   &too_large);
  const gboolean decoded =
      gdk_pixbuf_loader_write(loader, png, length, nullptr);
  const gboolean closed = gdk_pixbuf_loader_close(loader, nullptr);
  GdkPixbuf* pixbuf = gdk_pixbuf_loader_get_pixbuf(loader);
  if (too_large || !decoded || !closed || pixbuf == nullptr) return FALSE;

  GtkClipboard* clipboard = gtk_clipboard_get(GDK_SELECTION_CLIPBOARD);
  gtk_clipboard_set_image(clipboard, pixbuf);
  // Lets a clipboard manager keep the image after the app exits.
  gtk_clipboard_set_can_store(clipboard, nullptr, 0);
  gtk_clipboard_store(clipboard);
  return gtk_clipboard_wait_is_image_available(clipboard);
}

static void method_call_cb(FlMethodChannel* channel, FlMethodCall* call,
                           gpointer user_data) {
  g_autoptr(FlMethodResponse) response = nullptr;
  FlValue* args = fl_method_call_get_args(call);
  if (g_strcmp0(fl_method_call_get_name(call), "writePng") != 0) {
    response = FL_METHOD_RESPONSE(fl_method_not_implemented_response_new());
  } else {
    const gboolean stored =
        args != nullptr && fl_value_get_type(args) == FL_VALUE_TYPE_UINT8_LIST &&
        write_png(fl_value_get_uint8_list(args), fl_value_get_length(args));
    response = FL_METHOD_RESPONSE(
        fl_method_success_response_new(fl_value_new_bool(stored)));
  }
  fl_method_call_respond(call, response, nullptr);
}

void register_image_clipboard(FlView* view) {
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  FlMethodChannel* channel = fl_method_channel_new(
      fl_engine_get_binary_messenger(fl_view_get_engine(view)),
      "queravue/clipboard", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(channel, method_call_cb, nullptr,
                                            nullptr);
  g_object_set_data_full(G_OBJECT(view), "queravue-image-clipboard", channel,
                         g_object_unref);
}
