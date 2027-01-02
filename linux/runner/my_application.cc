#include "my_application.h"

#include <flutter_linux/flutter_linux.h>
#ifdef GDK_WINDOWING_X11
#include <gdk/gdkx.h>
#include <X11/extensions/shape.h>
#endif

#include <cmath>
#include <cstdlib>
#include <cstring>
#include <mutex>
#include <thread>
#include <vector>

#include "flutter/generated_plugin_registrant.h"
#include "hwdec_capability_probe.h"

struct _MyApplication {
  GtkApplication parent_instance;
  char** dart_entrypoint_arguments;
  FlView* view;
  FlMethodChannel* display_frame_channel;
  FlMethodChannel* hwdec_capability_channel;
};

G_DEFINE_TYPE(MyApplication, my_application, GTK_TYPE_APPLICATION)

namespace {

constexpr char kWindowDisplayFrameChannelName[] =
    "fly_narwhal/window_display_frame";
constexpr char kGetCurrentDisplayFrameMethod[] = "getCurrentDisplayFrame";
constexpr char kGetAllDisplaysMethod[] = "getAllDisplays";
constexpr char kHwdecCapabilityChannelName[] = "fly_narwhal/hwdec_capability";
constexpr char kProbeHwdecCapabilitiesMethod[] = "probeCapabilities";

// Keep in sync with LinuxWindowCornerClip's BorderRadius.
constexpr int kWindowCornerRadiusPx = 8;

// Override the theme's CSD border separately from Flutter's transparent clip.
// In particular, Breeze draws an inset rectangular outline in decoration;
// rounding only the window background leaves that outline outside the corners.
void configure_window_style(GtkWindow* window) {
  gtk_style_context_add_class(
      gtk_widget_get_style_context(GTK_WIDGET(window)), "rounded-flutter-window");
  g_autoptr(GtkCssProvider) provider = gtk_css_provider_new();
  gtk_css_provider_load_from_data(provider, R"css(
    window.rounded-flutter-window {
      background-color: transparent;
      border-radius: 8px;
    }
    window.rounded-flutter-window decoration {
      border-radius: 8px;
      border: none;
      box-shadow: none;
      background-color: transparent;
    }
    window.rounded-flutter-window.maximized,
    window.rounded-flutter-window.fullscreen,
    window.rounded-flutter-window.maximized decoration,
    window.rounded-flutter-window.fullscreen decoration {
      border-radius: 0;
    }
  )css", -1, nullptr);
  // The decoration CSS node has its own style context, so a provider on only
  // GtkWindow's context does not reach it. Scope the screen provider by class.
  gtk_style_context_add_provider_for_screen(
      gtk_widget_get_screen(GTK_WIDGET(window)), GTK_STYLE_PROVIDER(provider),
      GTK_STYLE_PROVIDER_PRIORITY_APPLICATION);
}

#ifdef GDK_WINDOWING_X11
void apply_x11_rounded_shape(GdkWindow* gdk_window) {
  int width = gdk_window_get_width(gdk_window);
  int height = gdk_window_get_height(gdk_window);
  if (width <= 0 || height <= 0) {
    return;
  }
  Display* display =
      gdk_x11_display_get_xdisplay(gdk_window_get_display(gdk_window));
  Window xwindow = gdk_x11_window_get_xid(gdk_window);

  // Draw the rounded silhouette into a 1-bit cairo mask, then blit it into
  // an X pixmap: bitmap_pad 32 matches cairo's 4-byte-aligned A1 stride, and
  // both use MSB-first bit order within each byte on little-endian hosts.
  cairo_surface_t* surface =
      cairo_image_surface_create(CAIRO_FORMAT_A1, width, height);
  cairo_t* cr = cairo_create(surface);
  const double r = kWindowCornerRadiusPx;
  cairo_new_sub_path(cr);
  cairo_arc(cr, width - r, r, r, -M_PI / 2, 0);
  cairo_arc(cr, width - r, height - r, r, 0, M_PI / 2);
  cairo_arc(cr, r, height - r, r, M_PI / 2, M_PI);
  cairo_arc(cr, r, r, r, M_PI, 3 * M_PI / 2);
  cairo_close_path(cr);
  cairo_set_source_rgba(cr, 1, 1, 1, 1);
  cairo_fill(cr);
  cairo_destroy(cr);
  cairo_surface_flush(surface);

  const int stride = cairo_image_surface_get_stride(surface);
  char* data = static_cast<char*>(
      malloc(static_cast<size_t>(stride) * static_cast<size_t>(height)));
  memcpy(data, cairo_image_surface_get_data(surface),
         static_cast<size_t>(stride) * static_cast<size_t>(height));
  cairo_surface_destroy(surface);

  Pixmap mask = XCreatePixmap(display, xwindow, width, height, 1);
  GC gc = XCreateGC(display, mask, 0, nullptr);
  XImage* image =
      XCreateImage(display, DefaultVisual(display, DefaultScreen(display)), 1,
                   XYBitmap, 0, data, width, height, 32, stride);
  XPutImage(display, mask, gc, image, 0, 0, 0, 0, width, height);
  XShapeCombineMask(display, xwindow, ShapeBounding, 0, 0, mask, ShapeSet);
  XFreePixmap(display, mask);
  XFreeGC(display, gc);
  XDestroyImage(image);  // frees `data` too
}
#endif

void apply_rounded_window_shape(GtkWindow* window) {
#ifdef GDK_WINDOWING_X11
  GdkWindow* gdk_window = gtk_widget_get_window(GTK_WIDGET(window));
  if (gdk_window != nullptr && GDK_IS_X11_WINDOW(gdk_window)) {
    const GdkWindowState state = gdk_window_get_state(gdk_window);
    if (state & (GDK_WINDOW_STATE_FULLSCREEN | GDK_WINDOW_STATE_MAXIMIZED)) {
      // Remove the previous bounding shape, including on same-size state
      // transitions for which GTK need not emit a configure event.
      gdk_window_shape_combine_region(gdk_window, nullptr, 0, 0);
    } else {
      apply_x11_rounded_shape(gdk_window);
    }
  }
#endif
}

gboolean on_window_configure_event(GtkWidget* widget,
                                   GdkEventConfigure* event,
                                   gpointer user_data) {
  apply_rounded_window_shape(GTK_WINDOW(widget));
  return FALSE;
}

gboolean on_window_state_event(GtkWidget* widget,
                                GdkEventWindowState* event,
                                gpointer user_data) {
  apply_rounded_window_shape(GTK_WINDOW(widget));
  return FALSE;
}

GtkWindow* get_window(MyApplication* self) {
  if (self->view == nullptr) {
    return nullptr;
  }

  return GTK_WINDOW(gtk_widget_get_toplevel(GTK_WIDGET(self->view)));
}

FlValue* build_display_frame_value(MyApplication* self) {
  GtkWindow* window = get_window(self);
  if (window == nullptr) {
    return nullptr;
  }

  GdkWindow* gdk_window = gtk_widget_get_window(GTK_WIDGET(window));
  if (gdk_window == nullptr) {
    return nullptr;
  }

  GdkDisplay* display = gdk_window_get_display(gdk_window);
  GdkMonitor* monitor = gdk_display_get_monitor_at_window(display, gdk_window);
  if (monitor == nullptr) {
    monitor = gdk_display_get_primary_monitor(display);
  }
  if (monitor == nullptr) {
    return nullptr;
  }

  GdkRectangle geometry;
  gdk_monitor_get_geometry(monitor, &geometry);

  FlValue* frame = fl_value_new_map();
  fl_value_set_string_take(frame, "x", fl_value_new_float(geometry.x));
  fl_value_set_string_take(frame, "y", fl_value_new_float(geometry.y));
  fl_value_set_string_take(frame, "width", fl_value_new_float(geometry.width));
  fl_value_set_string_take(frame, "height",
                           fl_value_new_float(geometry.height));
  return frame;
}

static FlMethodResponse* get_current_display_frame(MyApplication* self) {
  g_autoptr(FlValue) result = build_display_frame_value(self);
  if (result == nullptr) {
    return FL_METHOD_RESPONSE(
        fl_method_error_response_new("display-frame-error",
                                     "Current display frame is unavailable.",
                                     nullptr));
  }

  return FL_METHOD_RESPONSE(fl_method_success_response_new(result));
}

FlValue* build_rect_value(const GdkRectangle* rectangle) {
  FlValue* rect = fl_value_new_map();
  fl_value_set_string_take(rect, "x", fl_value_new_float(rectangle->x));
  fl_value_set_string_take(rect, "y", fl_value_new_float(rectangle->y));
  fl_value_set_string_take(rect, "width", fl_value_new_float(rectangle->width));
  fl_value_set_string_take(rect, "height",
                           fl_value_new_float(rectangle->height));
  return rect;
}

static FlMethodResponse* get_all_displays(MyApplication* self) {
  GdkDisplay* display = nullptr;
  GtkWindow* window = get_window(self);
  if (window != nullptr) {
    GdkWindow* gdk_window = gtk_widget_get_window(GTK_WIDGET(window));
    if (gdk_window != nullptr) {
      display = gdk_window_get_display(gdk_window);
    }
  }
  if (display == nullptr) {
    display = gdk_display_get_default();
  }
  if (display == nullptr) {
    return FL_METHOD_RESPONSE(
        fl_method_error_response_new("display-enumeration-error",
                                     "No display is available.", nullptr));
  }

  g_autoptr(FlValue) displays = fl_value_new_list();
  const int monitor_count = gdk_display_get_n_monitors(display);
  for (int index = 0; index < monitor_count; index++) {
    GdkMonitor* monitor = gdk_display_get_monitor(display, index);
    if (monitor == nullptr) {
      continue;
    }

    GdkRectangle geometry;
    gdk_monitor_get_geometry(monitor, &geometry);
    GdkRectangle workarea;
    gdk_monitor_get_workarea(monitor, &workarea);

    g_autofree gchar* id = g_strdup_printf("gdk-monitor-%d", index);
    FlValue* entry = fl_value_new_map();
    fl_value_set_string_take(entry, "id", fl_value_new_string(id));
    fl_value_set_string_take(entry, "monitorBounds",
                             build_rect_value(&geometry));
    fl_value_set_string_take(entry, "workArea", build_rect_value(&workarea));
    fl_value_set_string_take(entry, "isPrimary",
                             fl_value_new_bool(gdk_monitor_is_primary(monitor)));
    fl_value_set_string_take(
        entry, "scaleFactor",
        fl_value_new_float(
            static_cast<double>(gdk_monitor_get_scale_factor(monitor))));
    fl_value_append_take(displays, entry);
  }

  return FL_METHOD_RESPONSE(fl_method_success_response_new(displays));
}

static void display_frame_method_call_cb(FlMethodChannel* channel,
                                         FlMethodCall* method_call,
                                         gpointer user_data) {
  MyApplication* self = MY_APPLICATION(user_data);

  const gchar* method = fl_method_call_get_name(method_call);
  g_autoptr(FlMethodResponse) response = nullptr;
  if (strcmp(method, kGetCurrentDisplayFrameMethod) == 0) {
    response = get_current_display_frame(self);
  } else if (strcmp(method, kGetAllDisplaysMethod) == 0) {
    response = get_all_displays(self);
  } else {
    response = FL_METHOD_RESPONSE(fl_method_not_implemented_response_new());
  }

  fl_method_call_respond(method_call, response, nullptr);
}

// Coalesces concurrent native calls onto one background probe at a time. The
// Dart layer also probes at most once per process, but keeping a single native
// in-flight probe guarantees VA-API is never initialized concurrently here.
std::mutex g_hwdec_probe_mutex;
bool g_hwdec_probe_running = false;
std::vector<FlMethodCall*> g_hwdec_waiting_calls;

FlValue* build_hwdec_capability_value(
    const hwdec_capability::HwdecCapabilitySnapshot& snapshot) {
  FlValue* apis = fl_value_new_map();
  for (const auto& api : snapshot.apis) {
    if (api.codecs.empty()) {
      continue;
    }
    FlValue* codecs = fl_value_new_list();
    for (const auto& codec : api.codecs) {
      fl_value_append_take(codecs, fl_value_new_string(codec.c_str()));
    }
    FlValue* entry = fl_value_new_map();
    fl_value_set_string_take(entry, "codecs", codecs);
    fl_value_set_string_take(apis, api.api.c_str(), entry);
  }

  FlValue* adapters = fl_value_new_list();
  for (const auto& adapter : snapshot.adapters) {
    fl_value_append_take(adapters, fl_value_new_string(adapter.c_str()));
  }

  FlValue* result = fl_value_new_map();
  fl_value_set_string_take(result, "apis", apis);
  fl_value_set_string_take(result, "adapters", adapters);
  fl_value_set_string_take(
      result, "cudaDriverInitialized",
      fl_value_new_bool(snapshot.cuda_driver_initialized));
  fl_value_set_string_take(result, "nvcuvidAvailable",
                           fl_value_new_bool(snapshot.nvcuvid_available));
  return result;
}

struct HwdecProbeCompletion {
  hwdec_capability::HwdecCapabilitySnapshot snapshot;
  std::vector<FlMethodCall*> calls;
};

gboolean hwdec_probe_complete_on_main(gpointer user_data) {
  auto* completion = static_cast<HwdecProbeCompletion*>(user_data);

  g_autoptr(FlMethodResponse) response = FL_METHOD_RESPONSE(
      fl_method_success_response_new(
          build_hwdec_capability_value(completion->snapshot)));
  for (FlMethodCall* call : completion->calls) {
    fl_method_call_respond(call, response, nullptr);
    g_object_unref(call);
  }
  delete completion;
  return G_SOURCE_REMOVE;
}

void hwdec_capability_method_call_cb(FlMethodChannel* channel,
                                     FlMethodCall* method_call,
                                     gpointer user_data) {
  const gchar* method = fl_method_call_get_name(method_call);
  if (method == nullptr ||
      strcmp(method, kProbeHwdecCapabilitiesMethod) != 0) {
    g_autoptr(FlMethodResponse) response =
        FL_METHOD_RESPONSE(fl_method_not_implemented_response_new());
    fl_method_call_respond(method_call, response, nullptr);
    return;
  }

  bool start_worker = false;
  {
    std::lock_guard<std::mutex> lock(g_hwdec_probe_mutex);
    // Hold a strong reference across the background thread; released on the
    // main thread after fl_method_call_respond.
    g_hwdec_waiting_calls.push_back(
        FL_METHOD_CALL(g_object_ref(method_call)));
    if (!g_hwdec_probe_running) {
      g_hwdec_probe_running = true;
      start_worker = true;
    }
  }

  if (start_worker) {
    std::thread([]() {
      auto* completion = new HwdecProbeCompletion();
      try {
        completion->snapshot = hwdec_capability::ProbeHwdecCapabilities();
      } catch (...) {
        // Leave the snapshot empty on unexpected native failure so Dart
        // falls back safely instead of failing playback.
      }
      {
        std::lock_guard<std::mutex> lock(g_hwdec_probe_mutex);
        completion->calls.swap(g_hwdec_waiting_calls);
        // Reset under the same lock as the queue swap so calls arriving after
        // the swap start a fresh worker instead of being stranded.
        g_hwdec_probe_running = false;
      }
      g_main_context_invoke(nullptr, hwdec_probe_complete_on_main,
                            completion);
    }).detach();
  }
}

}  // namespace

// Called when first Flutter frame received.
static void first_frame_cb(MyApplication* self, FlView* view) {
  gtk_widget_show(gtk_widget_get_toplevel(GTK_WIDGET(view)));
}

// Implements GApplication::activate.
static void my_application_activate(GApplication* application) {
  MyApplication* self = MY_APPLICATION(application);
  GtkWindow* window =
      GTK_WINDOW(gtk_application_window_new(GTK_APPLICATION(application)));

  // Use a header bar so GTK takes ownership of the decorations (CSD).
  // Without it on Wayland, compositors such as KDE's KWin draw their own
  // server-side title bar, which ignores both gtk_window_set_decorated(FALSE)
  // and TitleBarStyle.hidden from window_manager. The header bar itself is
  // hidden by TitleBarStyle.hidden in app.dart before the window is shown.
  // If running on X and not using GNOME then just use a traditional title bar
  // in case the window manager does more exotic layout, e.g. tiling; the
  // undecorated request is honored there.
  gboolean use_header_bar = TRUE;
#ifdef GDK_WINDOWING_X11
  GdkScreen* screen = gtk_window_get_screen(window);
  if (GDK_IS_X11_SCREEN(screen)) {
    const gchar* wm_name = gdk_x11_screen_get_window_manager_name(screen);
    if (g_strcmp0(wm_name, "GNOME Shell") != 0) {
      use_header_bar = FALSE;
    }
  }
#endif
  if (use_header_bar) {
    GtkHeaderBar* header_bar = GTK_HEADER_BAR(gtk_header_bar_new());
    gtk_widget_show(GTK_WIDGET(header_bar));
    gtk_header_bar_set_title(header_bar, "fly_narwhal");
    // The app draws its own caption buttons (WindowCaption); never show the
    // GTK ones in case this bar becomes visible.
    gtk_header_bar_set_show_close_button(header_bar, FALSE);
    gtk_window_set_titlebar(window, GTK_WIDGET(header_bar));
  } else {
    gtk_window_set_title(window, "fly_narwhal");
    gtk_window_set_decorated(window, FALSE);
  }

  gtk_window_set_default_size(window, 1280, 720);
  // Select an alpha-capable visual before realization so clipped Flutter
  // corners expose the desktop, not an opaque native backing surface.
  GdkVisual* visual =
      gdk_screen_get_rgba_visual(gtk_widget_get_screen(GTK_WIDGET(window)));
  if (visual != nullptr) {
    gtk_widget_set_visual(GTK_WIDGET(window), visual);
  }
  configure_window_style(window);

  g_autoptr(FlDartProject) project = fl_dart_project_new();
  fl_dart_project_set_dart_entrypoint_arguments(
      project, self->dart_entrypoint_arguments);

  FlView* view = fl_view_new(project);
  self->view = view;
  GdkRGBA background_color;
  // Fully transparent so the Flutter-drawn rounded clip's corners show the
  // desktop behind the window instead of a solid square backing color.
  gdk_rgba_parse(&background_color, "#00000000");
  fl_view_set_background_color(view, &background_color);
  gtk_widget_show(GTK_WIDGET(view));
  gtk_container_add(GTK_CONTAINER(window), GTK_WIDGET(view));

  fl_register_plugins(FL_PLUGIN_REGISTRY(view));

  // Show the window when Flutter renders.
  // Requires the view to be realized so we can start rendering.
  g_signal_connect_swapped(view, "first-frame", G_CALLBACK(first_frame_cb),
                           self);
  gtk_widget_realize(GTK_WIDGET(view));

  apply_rounded_window_shape(window);
  g_signal_connect(window, "configure-event",
                   G_CALLBACK(on_window_configure_event), nullptr);
  g_signal_connect(window, "window-state-event",
                   G_CALLBACK(on_window_state_event), nullptr);

  // Expose the full monitor frame so Dart can build non-exclusive fullscreen.
  FlBinaryMessenger* messenger =
      fl_engine_get_binary_messenger(fl_view_get_engine(view));
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  self->display_frame_channel =
      fl_method_channel_new(messenger, kWindowDisplayFrameChannelName,
                            FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(
      self->display_frame_channel, display_frame_method_call_cb,
      g_object_ref(self), g_object_unref);

  self->hwdec_capability_channel =
      fl_method_channel_new(messenger, kHwdecCapabilityChannelName,
                            FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(
      self->hwdec_capability_channel, hwdec_capability_method_call_cb, self,
      nullptr);

  gtk_widget_grab_focus(GTK_WIDGET(view));
}

// Implements GApplication::local_command_line.
static gboolean my_application_local_command_line(GApplication* application,
                                                  gchar*** arguments,
                                                  int* exit_status) {
  MyApplication* self = MY_APPLICATION(application);
  // Strip out the first argument as it is the binary name.
  self->dart_entrypoint_arguments = g_strdupv(*arguments + 1);

  g_autoptr(GError) error = nullptr;
  if (!g_application_register(application, nullptr, &error)) {
    g_warning("Failed to register: %s", error->message);
    *exit_status = 1;
    return TRUE;
  }

  g_application_activate(application);
  *exit_status = 0;

  return TRUE;
}

// Implements GApplication::startup.
static void my_application_startup(GApplication* application) {
  // MyApplication* self = MY_APPLICATION(object);

  // Perform any actions required at application startup.

  G_APPLICATION_CLASS(my_application_parent_class)->startup(application);
}

// Implements GApplication::shutdown.
static void my_application_shutdown(GApplication* application) {
  // MyApplication* self = MY_APPLICATION(object);

  // Perform any actions required at application shutdown.

  G_APPLICATION_CLASS(my_application_parent_class)->shutdown(application);
}

// Implements GObject::dispose.
static void my_application_dispose(GObject* object) {
  MyApplication* self = MY_APPLICATION(object);
  g_clear_object(&self->display_frame_channel);
  g_clear_object(&self->hwdec_capability_channel);
  g_clear_pointer(&self->dart_entrypoint_arguments, g_strfreev);
  G_OBJECT_CLASS(my_application_parent_class)->dispose(object);
}

static void my_application_class_init(MyApplicationClass* klass) {
  G_APPLICATION_CLASS(klass)->activate = my_application_activate;
  G_APPLICATION_CLASS(klass)->local_command_line =
      my_application_local_command_line;
  G_APPLICATION_CLASS(klass)->startup = my_application_startup;
  G_APPLICATION_CLASS(klass)->shutdown = my_application_shutdown;
  G_OBJECT_CLASS(klass)->dispose = my_application_dispose;
}

static void my_application_init(MyApplication* self) {
  self->view = nullptr;
  self->display_frame_channel = nullptr;
  self->hwdec_capability_channel = nullptr;
}

MyApplication* my_application_new() {
  // Set the program name to the application ID, which helps various systems
  // like GTK and desktop environments map this running application to its
  // corresponding .desktop file. This ensures better integration by allowing
  // the application to be recognized beyond its binary name.
  g_set_prgname(APPLICATION_ID);

  return MY_APPLICATION(g_object_new(my_application_get_type(),
                                     "application-id", APPLICATION_ID, "flags",
                                     G_APPLICATION_NON_UNIQUE, nullptr));
}
