#include "my_application.h"

#include <flutter_linux/flutter_linux.h>
#ifdef GDK_WINDOWING_X11
#include <gdk/gdkx.h>
#endif

#include <cstring>

#include "flutter/generated_plugin_registrant.h"

// Areole unter Linux (Gegenstueck zu windows/runner/areole_native.cpp):
// - Einzelinstanz ueber GApplication (D-Bus-Name = APPLICATION_ID): ein zweiter
//   Start reicht seine Dateien an das laufende Fenster weiter und beendet sich.
//   Klappt die Anmeldung am Session-Bus nicht (z. B. Sandbox ohne Freigabe),
//   laeuft jede Instanz fuer sich.
// - Kanal "areole/window" (lib/features/files/window_bridge.dart):
//   Dart -> nativ: setTitle(String), setFullscreen(bool)
//   nativ -> Dart: openFiles(List<String>)
// - Fenstergroesse und "maximiert" in $XDG_CONFIG_HOME/areole/window.ini.

struct _MyApplication {
  GtkApplication parent_instance;
  char** dart_entrypoint_arguments;
  GtkWindow* window;
  GtkHeaderBar* header_bar;
  FlMethodChannel* channel;
  gint width;
  gint height;
  gboolean maximized;
};

G_DEFINE_TYPE(MyApplication, my_application, GTK_TYPE_APPLICATION)

static constexpr gint kDefaultWidth = 1280;
static constexpr gint kDefaultHeight = 800;
static constexpr const char* kTitle = "Areole";

// ------------------------------------------------------------ Fensterzustand

static gchar* placement_file() {
  return g_build_filename(g_get_user_config_dir(), "areole", "window.ini",
                          nullptr);
}

static void load_placement(MyApplication* self) {
  self->width = kDefaultWidth;
  self->height = kDefaultHeight;
  self->maximized = FALSE;
  g_autofree gchar* path = placement_file();
  g_autoptr(GKeyFile) file = g_key_file_new();
  if (!g_key_file_load_from_file(file, path, G_KEY_FILE_NONE, nullptr)) return;
  gint w = g_key_file_get_integer(file, "window", "width", nullptr);
  gint h = g_key_file_get_integer(file, "window", "height", nullptr);
  if (w >= 480 && h >= 360 && w <= 16384 && h <= 16384) {
    self->width = w;
    self->height = h;
  }
  self->maximized =
      g_key_file_get_boolean(file, "window", "maximized", nullptr);
}

static void save_placement(MyApplication* self) {
  g_autofree gchar* path = placement_file();
  g_autofree gchar* dir = g_path_get_dirname(path);
  if (g_mkdir_with_parents(dir, 0700) != 0) return;
  g_autoptr(GKeyFile) file = g_key_file_new();
  g_key_file_set_integer(file, "window", "width", self->width);
  g_key_file_set_integer(file, "window", "height", self->height);
  g_key_file_set_boolean(file, "window", "maximized", self->maximized);
  g_key_file_save_to_file(file, path, nullptr);
}

static gboolean window_state_cb(GtkWidget* widget, GdkEventWindowState* event,
                                gpointer user_data) {
  MyApplication* self = MY_APPLICATION(user_data);
  self->maximized =
      (event->new_window_state & GDK_WINDOW_STATE_MAXIMIZED) != 0;
  return FALSE;
}

static void size_allocate_cb(GtkWidget* widget, GdkRectangle* allocation,
                             gpointer user_data) {
  MyApplication* self = MY_APPLICATION(user_data);
  GdkWindow* gdk = gtk_widget_get_window(widget);
  if (gdk == nullptr) return;
  GdkWindowState state = gdk_window_get_state(gdk);
  // Nur die "normale" Groesse merken (nicht maximiert/Vollbild).
  if (state & (GDK_WINDOW_STATE_MAXIMIZED | GDK_WINDOW_STATE_FULLSCREEN |
               GDK_WINDOW_STATE_TILED)) {
    return;
  }
  gtk_window_get_size(GTK_WINDOW(widget), &self->width, &self->height);
}

static gboolean delete_cb(GtkWidget* widget, GdkEvent* event,
                          gpointer user_data) {
  save_placement(MY_APPLICATION(user_data));
  return FALSE;
}

// Fenster weg (auch ohne Schliessen-Knopf): Groesse sichern und den Kanal
// loesen, solange die Engine noch lebt.
static void destroy_cb(GtkWidget* widget, gpointer user_data) {
  MyApplication* self = MY_APPLICATION(user_data);
  save_placement(self);
  g_clear_object(&self->channel);
  self->window = nullptr;
  self->header_bar = nullptr;
}

// ------------------------------------------------------------ Kanal

static void set_title(MyApplication* self, const gchar* title) {
  if (self->window == nullptr) return;
  gtk_window_set_title(self->window, title);
  if (self->header_bar != nullptr) {
    gtk_header_bar_set_title(self->header_bar, title);
  }
}

static void method_call_cb(FlMethodChannel* channel, FlMethodCall* call,
                           gpointer user_data) {
  MyApplication* self = MY_APPLICATION(user_data);
  const gchar* method = fl_method_call_get_name(call);
  FlValue* args = fl_method_call_get_args(call);
  g_autoptr(FlMethodResponse) response = nullptr;
  if (strcmp(method, "setTitle") == 0) {
    if (args != nullptr && fl_value_get_type(args) == FL_VALUE_TYPE_STRING) {
      set_title(self, fl_value_get_string(args));
      response = FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr));
    } else {
      response = FL_METHOD_RESPONSE(fl_method_error_response_new(
          "bad_args", "setTitle erwartet einen Text", nullptr));
    }
  } else if (strcmp(method, "setFullscreen") == 0) {
    gboolean on = args != nullptr &&
                  fl_value_get_type(args) == FL_VALUE_TYPE_BOOL &&
                  fl_value_get_bool(args);
    if (self->window != nullptr) {
      if (on) {
        gtk_window_fullscreen(self->window);
      } else {
        gtk_window_unfullscreen(self->window);
      }
    }
    response =
        FL_METHOD_RESPONSE(fl_method_success_response_new(fl_value_new_bool(
            self->window != nullptr)));
  } else {
    response = FL_METHOD_RESPONSE(fl_method_not_implemented_response_new());
  }
  fl_method_call_respond(call, response, nullptr);
}

// Dateien aus einem weiteren Programmstart an Dart geben.
static void send_open_files(MyApplication* self, GFile** files, gint n_files) {
  if (self->channel == nullptr || n_files <= 0) return;
  g_autoptr(FlValue) list = fl_value_new_list();
  for (gint i = 0; i < n_files; i++) {
    g_autofree gchar* path = g_file_get_path(files[i]);
    if (path != nullptr) {
      fl_value_append_take(list, fl_value_new_string(path));
    } else {
      g_autofree gchar* uri = g_file_get_uri(files[i]);
      fl_value_append_take(list, fl_value_new_string(uri));
    }
  }
  fl_method_channel_invoke_method(self->channel, "openFiles", list, nullptr,
                                  nullptr, nullptr);
}

// ------------------------------------------------------------ Fenster

// Called when first Flutter frame received.
static void first_frame_cb(MyApplication* self, FlView* view) {
  gtk_widget_show(gtk_widget_get_toplevel(GTK_WIDGET(view)));
}

// Implements GApplication::activate.
static void my_application_activate(GApplication* application) {
  MyApplication* self = MY_APPLICATION(application);
  if (self->window != nullptr) {
    // Weiterer Start ohne Dateien: vorhandenes Fenster nach vorn.
    gtk_window_present(self->window);
    return;
  }
  GtkWindow* window =
      GTK_WINDOW(gtk_application_window_new(GTK_APPLICATION(application)));
  self->window = window;

  // Use a header bar when running in GNOME as this is the common style used
  // by applications and is the setup most users will be using (e.g. Ubuntu
  // desktop).
  // If running on X and not using GNOME then just use a traditional title bar
  // in case the window manager does more exotic layout, e.g. tiling.
  // If running on Wayland assume the header bar will work (may need changing
  // if future cases occur).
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
    gtk_header_bar_set_show_close_button(header_bar, TRUE);
    gtk_window_set_titlebar(window, GTK_WIDGET(header_bar));
    self->header_bar = header_bar;
  }
  set_title(self, kTitle);
  // Symbol aus dem Icon-Thema (.deb/Snap), sonst neben dem Programm (tar.gz).
  gtk_window_set_icon_name(window, APPLICATION_ID);
  g_autofree gchar* exe = g_file_read_link("/proc/self/exe", nullptr);
  if (exe != nullptr) {
    g_autofree gchar* dir = g_path_get_dirname(exe);
    g_autofree gchar* icon =
        g_build_filename(dir, "data", "areole.png", nullptr);
    if (g_file_test(icon, G_FILE_TEST_EXISTS)) {
      gtk_window_set_icon_from_file(window, icon, nullptr);
    }
  }

  load_placement(self);
  gtk_window_set_default_size(window, self->width, self->height);
  if (self->maximized) gtk_window_maximize(window);
  g_signal_connect(window, "window-state-event", G_CALLBACK(window_state_cb),
                   self);
  g_signal_connect(window, "size-allocate", G_CALLBACK(size_allocate_cb),
                   self);
  g_signal_connect(window, "delete-event", G_CALLBACK(delete_cb), self);
  g_signal_connect(window, "destroy", G_CALLBACK(destroy_cb), self);

  g_autoptr(FlDartProject) project = fl_dart_project_new();
  fl_dart_project_set_dart_entrypoint_arguments(
      project, self->dart_entrypoint_arguments);

  FlView* view = fl_view_new(project);
  GdkRGBA background_color;
  // Hintergrund bis zum ersten Bild: Flaeche der App (hell).
  gdk_rgba_parse(&background_color, "#F1F4F6");
  fl_view_set_background_color(view, &background_color);
  gtk_widget_show(GTK_WIDGET(view));
  gtk_container_add(GTK_CONTAINER(window), GTK_WIDGET(view));

  // Show the window when Flutter renders.
  // Requires the view to be realized so we can start rendering.
  g_signal_connect_swapped(view, "first-frame", G_CALLBACK(first_frame_cb),
                           self);
  gtk_widget_realize(GTK_WIDGET(view));

  fl_register_plugins(FL_PLUGIN_REGISTRY(view));

  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  self->channel = fl_method_channel_new(
      fl_engine_get_binary_messenger(fl_view_get_engine(view)), "areole/window",
      FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(self->channel, method_call_cb,
                                            self, nullptr);

  gtk_widget_grab_focus(GTK_WIDGET(view));
}

// Implements GApplication::open (Dateien aus einem weiteren Programmstart).
static void my_application_open(GApplication* application, GFile** files,
                                gint n_files, const gchar* hint) {
  MyApplication* self = MY_APPLICATION(application);
  if (self->window == nullptr) {
    my_application_activate(application);
  }
  send_open_files(self, files, n_files);
  gtk_window_present(self->window);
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
    // Kein Session-Bus bzw. Name nicht erlaubt: ohne Einzelinstanz weiter.
    g_clear_error(&error);
    g_application_set_flags(
        application, static_cast<GApplicationFlags>(
                         G_APPLICATION_NON_UNIQUE | G_APPLICATION_HANDLES_OPEN));
    if (!g_application_register(application, nullptr, &error)) {
      g_warning("Failed to register: %s", error->message);
      *exit_status = 1;
      return TRUE;
    }
  }

  if (g_application_get_is_remote(application)) {
    // Areole laeuft schon: Dateien dorthin geben, dieser Start endet.
    GPtrArray* files = g_ptr_array_new_with_free_func(g_object_unref);
    for (gchar** arg = self->dart_entrypoint_arguments; *arg != nullptr;
         arg++) {
      if ((*arg)[0] == '-') continue;
      g_ptr_array_add(files, g_file_new_for_commandline_arg(*arg));
    }
    if (files->len > 0) {
      g_application_open(application,
                         reinterpret_cast<GFile**>(files->pdata),
                         static_cast<gint>(files->len), "");
    } else {
      g_application_activate(application);
    }
    g_ptr_array_unref(files);
    *exit_status = 0;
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
  G_OBJECT_CLASS(my_application_parent_class)->dispose(object);
}

static void my_application_class_init(MyApplicationClass* klass) {
  G_APPLICATION_CLASS(klass)->activate = my_application_activate;
  G_APPLICATION_CLASS(klass)->open = my_application_open;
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

  return MY_APPLICATION(g_object_new(my_application_get_type(),
                                     "application-id", APPLICATION_ID, "flags",
                                     G_APPLICATION_HANDLES_OPEN, nullptr));
}
