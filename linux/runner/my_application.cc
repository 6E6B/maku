#include "my_application.h"

#include <flutter_linux/flutter_linux.h>

#include <cmath>
#include <cstring>
#include <unistd.h>

#ifdef GDK_WINDOWING_X11
#include <gdk/gdkx.h>
#endif

#include "flutter/generated_plugin_registrant.h"

// Corner radius of a floating window, in logical pixels. The app clips itself to
// the radius it is sent (lib/shell/window.dart), so the two always match.
static constexpr int kCornerRadius = 10;

struct _MyApplication {
  GtkApplication parent_instance;
  char** dart_entrypoint_arguments;
  GtkWindow* window;
  // "maku/window": the app's title bar drives the window through it, and it
  // reports the window's state back.
  FlMethodChannel* channel;
  // Picture in picture: the window shrinks to a small, always-on-top video,
  // and goes back to how it was after.
  gboolean pip;
  gint saved_width, saved_height, saved_x, saved_y;
  gboolean saved_maximized, saved_fullscreen;
  guint unload_script;
};

G_DEFINE_TYPE(MyApplication, my_application, GTK_TYPE_APPLICATION)

// --- Window state ------------------------------------------------------------

static constexpr GdkWindowState kSquare = static_cast<GdkWindowState>(
    GDK_WINDOW_STATE_MAXIMIZED | GDK_WINDOW_STATE_FULLSCREEN |
    GDK_WINDOW_STATE_TILED | GDK_WINDOW_STATE_TOP_TILED |
    GDK_WINDOW_STATE_RIGHT_TILED | GDK_WINDOW_STATE_BOTTOM_TILED |
    GDK_WINDOW_STATE_LEFT_TILED);

// What the title bar needs to know. The corners are square while the window
// fills the screen or is snapped to an edge, and when nothing can composite
// the transparent corners (a bare X11 session).
static FlValue* window_state(GtkWindow* window, GdkWindowState state) {
  gboolean composited =
      gdk_screen_is_composited(gtk_window_get_screen(window));
  gboolean rounded = composited && (state & kSquare) == 0;
  FlValue* map = fl_value_new_map();
  fl_value_set_string_take(
      map, "maximized",
      fl_value_new_bool((state & GDK_WINDOW_STATE_MAXIMIZED) != 0));
  fl_value_set_string_take(
      map, "fullscreen",
      fl_value_new_bool((state & GDK_WINDOW_STATE_FULLSCREEN) != 0));
  fl_value_set_string_take(map, "active",
                           fl_value_new_bool(gtk_window_is_active(window)));
  fl_value_set_string_take(map, "radius",
                           fl_value_new_int(rounded ? kCornerRadius : 0));
  return map;
}

static GdkWindowState current_state(GtkWindow* window) {
  GdkWindow* gdk = gtk_widget_get_window(GTK_WIDGET(window));
  return gdk != nullptr ? gdk_window_get_state(gdk)
                        : static_cast<GdkWindowState>(0);
}

static void send_state(MyApplication* self, GdkWindowState state) {
  if (self->channel == nullptr || self->window == nullptr) return;
  g_autoptr(FlValue) args = window_state(self->window, state);
  fl_method_channel_invoke_method(self->channel, "state", args, nullptr,
                                  nullptr, nullptr);
}

static gboolean on_window_state(GtkWidget*, GdkEventWindowState* event,
                                gpointer data) {
  send_state(MY_APPLICATION(data), event->new_window_state);
  return FALSE;
}

static void on_active(GObject*, GParamSpec*, gpointer data) {
  MyApplication* self = MY_APPLICATION(data);
  send_state(self, current_state(self->window));
}

// Connected with the window as its data, so it goes away with the window.
static void on_composited(GdkScreen*, gpointer data) {
  GtkWindow* window = GTK_WINDOW(data);
  GtkApplication* app = gtk_window_get_application(window);
  if (app != nullptr) send_state(MY_APPLICATION(app), current_state(window));
}

static void on_destroy(GtkWidget*, gpointer data) {
  MyApplication* self = MY_APPLICATION(data);
  self->window = nullptr;
  g_clear_object(&self->channel);
}

// --- Pointer hand-off --------------------------------------------------------

static GdkDevice* pointer_of(GtkWindow* window) {
  GdkDisplay* display = gtk_widget_get_display(GTK_WIDGET(window));
  return gdk_seat_get_pointer(gdk_display_get_default_seat(display));
}

// A move or the window menu hands the pointer to the compositor, so the button
// release never reaches Flutter, and it would swallow the next click as part of
// the press it still thinks is held. Give it the release first.
static void release_button(GtkWindow* window, guint button) {
  GdkDevice* pointer = pointer_of(window);
  gint x, y;
  GdkWindow* target = gdk_device_get_window_at_position(pointer, &x, &y);
  if (target == nullptr) return;
  GdkEvent* event = gdk_event_new(GDK_BUTTON_RELEASE);
  event->button.window = GDK_WINDOW(g_object_ref(target));
  event->button.send_event = TRUE;
  event->button.time = GDK_CURRENT_TIME;
  event->button.x = x;
  event->button.y = y;
  event->button.button = button;
  event->button.state = button == 1 ? GDK_BUTTON1_MASK : GDK_BUTTON3_MASK;
  gdk_event_set_device(event, pointer);
  gtk_main_do_event(event);
  gdk_event_free(event);
}

// Called once the pointer has moved a few pixels with the button held, so the
// compositor still has the press it needs to start the move.
static void begin_drag(GtkWindow* window) {
  gint x, y;
  gdk_device_get_position(pointer_of(window), nullptr, &x, &y);
  release_button(window, 1);
  gtk_window_begin_move_drag(window, 1, x, y, GDK_CURRENT_TIME);
}

// The compositor's own window menu (move, resize, keep above, other desktops).
static void show_window_menu(GtkWindow* window) {
  GdkWindow* gdk = gtk_widget_get_window(GTK_WIDGET(window));
  if (gdk == nullptr) return;
  GdkDevice* pointer = pointer_of(window);
  gdouble x, y;
  gdk_window_get_device_position_double(gdk, pointer, &x, &y, nullptr);
  gint root_x, root_y;
  gdk_device_get_position(pointer, nullptr, &root_x, &root_y);
  GdkEvent* event = gdk_event_new(GDK_BUTTON_PRESS);
  event->button.window = GDK_WINDOW(g_object_ref(gdk));
  event->button.time = GDK_CURRENT_TIME;
  event->button.x = x;
  event->button.y = y;
  event->button.x_root = root_x;
  event->button.y_root = root_y;
  event->button.button = 3;
  gdk_event_set_device(event, pointer);
  release_button(window, 3);
  gdk_window_show_window_menu(gdk, event);
  gdk_event_free(event);
}

// --- Picture in picture ------------------------------------------------------

// Width of the floating window, and its gap to the screen's edges.
static constexpr int kPipWidth = 480;
static constexpr int kPipMargin = 24;
static constexpr int kMinWidth = 420, kMinHeight = 520;

static void set_min_size(GtkWindow* window, int width, int height) {
  GdkGeometry hints = {};
  hints.min_width = width;
  hints.min_height = height;
  gtk_window_set_geometry_hints(window, nullptr, &hints, GDK_HINT_MIN_SIZE);
}

static gboolean is_x11(GtkWindow* window) {
#ifdef GDK_WINDOWING_X11
  return GDK_IS_X11_DISPLAY(gtk_widget_get_display(GTK_WIDGET(window)));
#else
  return FALSE;
#endif
}

static gboolean is_kde() {
  const gchar* desktop = g_getenv("XDG_CURRENT_DESKTOP");
  return desktop != nullptr && strstr(desktop, "KDE") != nullptr;
}

static constexpr const char* kScriptName = "maku-pip";

static GVariant* kwin_call(GDBusConnection* bus, const gchar* path,
                           const gchar* iface, const gchar* method,
                           GVariant* args, GError** error) {
  return g_dbus_connection_call_sync(bus, "org.kde.KWin", path, iface, method,
                                     args, nullptr, G_DBUS_CALL_FLAGS_NONE,
                                     1000, nullptr, error);
}

static void kwin_unload(GDBusConnection* bus) {
  g_autoptr(GVariant) ignored =
      kwin_call(bus, "/Scripting", "org.kde.kwin.Scripting", "unloadScript",
                g_variant_new("(s)", kScriptName), nullptr);
}

static gboolean on_unload_script(gpointer data) {
  MyApplication* self = MY_APPLICATION(data);
  self->unload_script = 0;
  g_autoptr(GDBusConnection) bus =
      g_bus_get_sync(G_BUS_TYPE_SESSION, nullptr, nullptr);
  if (bus != nullptr) kwin_unload(bus);
  return G_SOURCE_REMOVE;
}

// Wayland lets no window keep itself on top or say where it goes, but KWin
// runs scripts it is sent over D-Bus. This one finds the app's window by its
// process, sets keep-above, and moves it: into the bottom-right corner while
// it floats, and back to the middle of the screen after. KWin reads the file
// in the background, so the script is unloaded a little later.
static gboolean kwin_place(MyApplication* self, gboolean above, int width,
                           int height) {
  g_autoptr(GError) error = nullptr;
  g_autoptr(GDBusConnection) bus =
      g_bus_get_sync(G_BUS_TYPE_SESSION, nullptr, &error);
  if (bus == nullptr) return FALSE;

  g_autofree gchar* where =
      above ? g_strdup_printf(
                  "x: a.x + a.width - %d, y: a.y + a.height - %d",
                  width + kPipMargin, height + kPipMargin)
            : g_strdup_printf(
                  "x: a.x + (a.width - %d) / 2, y: a.y + (a.height - %d) / 2",
                  width, height);
  g_autofree gchar* script = g_strdup_printf(
      "const list = workspace.windowList ? workspace.windowList()"
      " : workspace.clientList();\n"
      "for (const w of list) {\n"
      "  if (w.pid !== %d || !w.normalWindow) continue;\n"
      "  w.keepAbove = %s;\n"
      "  const a = workspace.clientArea(KWin.MaximizeArea, w);\n"
      "  try { w.frameGeometry = {%s, width: %d, height: %d}; } catch (e) {}\n"
      "}\n",
      getpid(), above ? "true" : "false", where, width, height);

  g_autofree gchar* file =
      g_build_filename(g_get_user_runtime_dir(), "maku-pip.js", nullptr);
  if (!g_file_set_contents(file, script, -1, &error)) return FALSE;

  if (self->unload_script != 0) {
    g_source_remove(self->unload_script);
    self->unload_script = 0;
  }
  kwin_unload(bus);
  g_autoptr(GVariant) loaded =
      kwin_call(bus, "/Scripting", "org.kde.kwin.Scripting", "loadScript",
                g_variant_new("(ss)", file, kScriptName), &error);
  if (loaded == nullptr) return FALSE;
  gint id = -1;
  g_variant_get(loaded, "(i)", &id);
  if (id < 0) return FALSE;

  // Plasma 6 and late Plasma 5 put the script here; earlier ones at "/<id>".
  g_autofree gchar* path = g_strdup_printf("/Scripting/Script%d", id);
  g_autoptr(GVariant) ran =
      kwin_call(bus, path, "org.kde.kwin.Script", "run", nullptr, nullptr);
  if (ran == nullptr) {
    g_autofree gchar* old_path = g_strdup_printf("/%d", id);
    g_autoptr(GVariant) ran_old = kwin_call(bus, old_path, "org.kde.kwin.Script",
                                            "run", nullptr, &error);
    if (ran_old == nullptr) {
      kwin_unload(bus);
      return FALSE;
    }
  }
  self->unload_script = g_timeout_add_seconds(3, on_unload_script, self);
  return TRUE;
}

// Shrinks the window to a small video of the given width over height and keeps
// it above the others. Returns whether it could keep it above.
static gboolean enter_pip(MyApplication* self, double aspect) {
  GtkWindow* window = self->window;
  if (!std::isfinite(aspect) || aspect <= 0) aspect = 16.0 / 9.0;
  aspect = CLAMP(aspect, 0.5, 2.4);
  int width = aspect >= 1 ? kPipWidth : static_cast<int>(kPipWidth * aspect);
  int height = static_cast<int>(std::lround(width / aspect));

  if (!self->pip) {
    GdkWindowState state = current_state(window);
    self->saved_maximized = (state & GDK_WINDOW_STATE_MAXIMIZED) != 0;
    self->saved_fullscreen = (state & GDK_WINDOW_STATE_FULLSCREEN) != 0;
    gtk_window_get_size(window, &self->saved_width, &self->saved_height);
    gtk_window_get_position(window, &self->saved_x, &self->saved_y);
    self->pip = TRUE;
  }

  if (self->saved_fullscreen) gtk_window_unfullscreen(window);
  if (self->saved_maximized) gtk_window_unmaximize(window);
  set_min_size(window, 160, 90);
  gtk_window_resize(window, width, height);

  if (is_x11(window)) {
    GdkWindow* gdk = gtk_widget_get_window(GTK_WIDGET(window));
    GdkDisplay* display = gtk_widget_get_display(GTK_WIDGET(window));
    GdkMonitor* monitor =
        gdk != nullptr ? gdk_display_get_monitor_at_window(display, gdk)
                       : gdk_display_get_primary_monitor(display);
    if (monitor != nullptr) {
      GdkRectangle area;
      gdk_monitor_get_workarea(monitor, &area);
      gtk_window_move(window, area.x + area.width - width - kPipMargin,
                      area.y + area.height - height - kPipMargin);
    }
    gtk_window_set_keep_above(window, TRUE);
    return TRUE;
  }
  if (is_kde()) return kwin_place(self, TRUE, width, height);
  return FALSE;
}

static void exit_pip(MyApplication* self) {
  if (!self->pip) return;
  self->pip = FALSE;
  GtkWindow* window = self->window;
  set_min_size(window, kMinWidth, kMinHeight);
  gtk_window_resize(window, self->saved_width, self->saved_height);
  if (is_x11(window)) {
    gtk_window_set_keep_above(window, FALSE);
    gtk_window_move(window, self->saved_x, self->saved_y);
  } else if (is_kde()) {
    kwin_place(self, FALSE, self->saved_width, self->saved_height);
  }
  if (self->saved_maximized) gtk_window_maximize(window);
  if (self->saved_fullscreen) gtk_window_fullscreen(window);
}

// --- Channel -----------------------------------------------------------------

static void on_method_call(FlMethodChannel*, FlMethodCall* call,
                           gpointer data) {
  MyApplication* self = MY_APPLICATION(data);
  GtkWindow* window = self->window;
  if (window == nullptr) return;
  const gchar* method = fl_method_call_get_name(call);
  g_autoptr(FlValue) result = nullptr;
  gboolean known = TRUE;

  if (strcmp(method, "state") == 0) {
    result = window_state(window, current_state(window));
  } else if (strcmp(method, "minimize") == 0) {
    gtk_window_iconify(window);
  } else if (strcmp(method, "toggleMaximize") == 0) {
    if (gtk_window_is_maximized(window)) {
      gtk_window_unmaximize(window);
    } else {
      gtk_window_maximize(window);
    }
  } else if (strcmp(method, "setFullscreen") == 0) {
    FlValue* args = fl_method_call_get_args(call);
    if (args != nullptr && fl_value_get_type(args) == FL_VALUE_TYPE_BOOL &&
        fl_value_get_bool(args)) {
      gtk_window_fullscreen(window);
    } else {
      gtk_window_unfullscreen(window);
    }
  } else if (strcmp(method, "close") == 0) {
    gtk_window_close(window);
  } else if (strcmp(method, "startDrag") == 0) {
    begin_drag(window);
  } else if (strcmp(method, "showMenu") == 0) {
    show_window_menu(window);
  } else if (strcmp(method, "enterPip") == 0) {
    FlValue* args = fl_method_call_get_args(call);
    FlValue* aspect = args != nullptr &&
                              fl_value_get_type(args) == FL_VALUE_TYPE_MAP
                          ? fl_value_lookup_string(args, "aspect")
                          : nullptr;
    double ratio = aspect != nullptr &&
                           fl_value_get_type(aspect) == FL_VALUE_TYPE_FLOAT
                       ? fl_value_get_float(aspect)
                       : 16.0 / 9.0;
    result = fl_value_new_bool(enter_pip(self, ratio));
  } else if (strcmp(method, "exitPip") == 0) {
    exit_pip(self);
  } else {
    known = FALSE;
  }

  g_autoptr(FlMethodResponse) response =
      known ? FL_METHOD_RESPONSE(fl_method_success_response_new(result))
            : FL_METHOD_RESPONSE(fl_method_not_implemented_response_new());
  fl_method_call_respond(call, response, nullptr);
}

// --- Application -------------------------------------------------------------

// Called when first Flutter frame received.
static void first_frame_cb(MyApplication* self, FlView* view) {
  gtk_widget_show(gtk_widget_get_toplevel(GTK_WIDGET(view)));
}

// The app draws its own title bar. An empty titlebar widget that is never shown
// switches GTK to client-side decorations without drawing a bar, which keeps the
// window's shadow and its resize edges. The window paints nothing itself, so the
// corners the app leaves transparent show the desktop.
static void frame_window(GtkWindow* window) {
  gtk_window_set_titlebar(window, gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 0));

  GdkScreen* screen = gtk_window_get_screen(window);
  GdkVisual* visual = gdk_screen_get_rgba_visual(screen);
  if (visual != nullptr) gtk_widget_set_visual(GTK_WIDGET(window), visual);

  gtk_style_context_add_class(gtk_widget_get_style_context(GTK_WIDGET(window)),
                              "maku");
  g_autofree gchar* rules = g_strdup_printf(
      "window.maku { background-color: transparent; }"
      "window.maku decoration { border-radius: %dpx; }"
      "window.maku.maximized decoration, window.maku.fullscreen decoration,"
      "window.maku.tiled decoration, window.maku.tiled-top decoration,"
      "window.maku.tiled-right decoration, window.maku.tiled-bottom decoration,"
      "window.maku.tiled-left decoration { border-radius: 0; }",
      kCornerRadius);
  g_autoptr(GtkCssProvider) css = gtk_css_provider_new();
  gtk_css_provider_load_from_data(css, rules, -1, nullptr);
  gtk_style_context_add_provider_for_screen(
      screen, GTK_STYLE_PROVIDER(css),
      GTK_STYLE_PROVIDER_PRIORITY_APPLICATION);
}

// Implements GApplication::activate.
static void my_application_activate(GApplication* application) {
  MyApplication* self = MY_APPLICATION(application);

  GtkWindow* window =
      GTK_WINDOW(gtk_application_window_new(GTK_APPLICATION(application)));
  self->window = window;
  gtk_window_set_title(window, "Maku");
  gtk_window_set_default_size(window, 1280, 800);
  // Below 760 wide the app switches to its compact layout, so it still fits.
  set_min_size(window, kMinWidth, kMinHeight);
  frame_window(window);

  g_autoptr(FlDartProject) project = fl_dart_project_new();
  g_autofree gchar* icon_path = g_build_filename(
      fl_dart_project_get_assets_path(project), "assets", "icon.svg", nullptr);
  gtk_window_set_icon_from_file(window, icon_path, nullptr);
  fl_dart_project_set_dart_entrypoint_arguments(
      project, self->dart_entrypoint_arguments);

  FlView* view = fl_view_new(project);
  GdkRGBA background_color;
  gdk_rgba_parse(&background_color, "#00000000");
  fl_view_set_background_color(view, &background_color);
  gtk_widget_show(GTK_WIDGET(view));
  gtk_container_add(GTK_CONTAINER(window), GTK_WIDGET(view));

  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  self->channel = fl_method_channel_new(
      fl_engine_get_binary_messenger(fl_view_get_engine(view)), "maku/window",
      FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(self->channel, on_method_call, self,
                                            nullptr);
  g_signal_connect(window, "window-state-event", G_CALLBACK(on_window_state),
                   self);
  g_signal_connect(window, "notify::is-active", G_CALLBACK(on_active), self);
  g_signal_connect(window, "destroy", G_CALLBACK(on_destroy), self);
  g_signal_connect_object(gtk_window_get_screen(window), "composited-changed",
                          G_CALLBACK(on_composited), window,
                          static_cast<GConnectFlags>(0));

  // Show the window when Flutter renders.
  // Requires the view to be realized so we can start rendering.
  g_signal_connect_swapped(view, "first-frame", G_CALLBACK(first_frame_cb),
                           self);
  gtk_widget_realize(GTK_WIDGET(view));

  fl_register_plugins(FL_PLUGIN_REGISTRY(view));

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
  G_APPLICATION_CLASS(my_application_parent_class)->startup(application);
}

// Implements GApplication::shutdown.
static void my_application_shutdown(GApplication* application) {
  G_APPLICATION_CLASS(my_application_parent_class)->shutdown(application);
}

// Implements GObject::dispose.
static void my_application_dispose(GObject* object) {
  MyApplication* self = MY_APPLICATION(object);
  g_clear_pointer(&self->dart_entrypoint_arguments, g_strfreev);
  g_clear_object(&self->channel);
  if (self->unload_script != 0) {
    g_source_remove(self->unload_script);
    on_unload_script(self);
  }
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

static void my_application_init(MyApplication* self) {}

MyApplication* my_application_new() {
  // Set the program name to the application ID, which helps various systems
  // like GTK and desktop environments map this running application to its
  // corresponding .desktop file. This ensures better integration by allowing
  // the application to be recognized beyond its binary name.
  g_set_prgname(APPLICATION_ID);
  g_set_application_name("Maku");

  return MY_APPLICATION(g_object_new(my_application_get_type(),
                                     "application-id", APPLICATION_ID, "flags",
                                     G_APPLICATION_NON_UNIQUE, nullptr));
}
