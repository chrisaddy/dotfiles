/* Clear the gaps on PGTK's own surface. A separate Wayland overlay can
   cover Emacs pixels, but can't make them show the wallpaper underneath. */
#include <emacs-module.h>
#include <gtk/gtk.h>

int plugin_is_GPL_compatible;

typedef struct {
    int left, top, right, bottom, radius, ring;
} Pane;

typedef struct {
    ptrdiff_t count;
    Pane panes[];
} Layout;

static void outline(cairo_t *cr, const Pane *p, int outset) {
    double r = p->radius;
    double x = p->left + r, y = p->top + r;
    double right = p->right - r, bottom = p->bottom - r;
    r += outset;
    cairo_new_sub_path(cr);
    cairo_arc(cr, right, y, r, -G_PI_2, 0);
    cairo_arc(cr, right, bottom, r, 0, G_PI_2);
    cairo_arc(cr, x, bottom, r, G_PI_2, G_PI);
    cairo_arc(cr, x, y, r, G_PI, 3 * G_PI_2);
    cairo_close_path(cr);
}

static gboolean draw_trim(GtkWidget *widget, cairo_t *cr, gpointer data) {
    const Layout *layout = g_object_get_data(G_OBJECT(widget), "ewm-trim");
    cairo_save(cr);
    cairo_set_fill_rule(cr, CAIRO_FILL_RULE_EVEN_ODD);
    cairo_rectangle(cr, 0, 0, gtk_widget_get_allocated_width(widget),
                    gtk_widget_get_allocated_height(widget));
    for (ptrdiff_t i = 0; i < layout->count; i++)
        outline(cr, &layout->panes[i], 0);
    cairo_set_operator(cr, CAIRO_OPERATOR_CLEAR);
    cairo_fill(cr);

    /* Keep the stroke outside the pane: EWM composites clients over it. */
    cairo_set_operator(cr, CAIRO_OPERATOR_OVER);
    cairo_set_line_width(cr, 2);
    for (ptrdiff_t i = 0; i < layout->count; i++) {
        const Pane *p = &layout->panes[i];
        if (!p->ring) continue;
        outline(cr, p, 1);
        if (p->ring == 2) cairo_set_source_rgb(cr, 0.73, 0.60, 0.97);
        else cairo_set_source_rgb(cr, 0.23, 0.25, 0.36);
        cairo_stroke(cr);
    }
    cairo_restore(cr);
    return FALSE;
}

/* PGTK draws into an EmacsFixed nested inside the frame's GtkWindow. */
static void find_canvas(GtkWidget *widget, gpointer data) {
    GtkWidget **canvas = data;
    if (*canvas) return;
    if (GTK_IS_FIXED(widget)) *canvas = widget;
    else if (GTK_IS_CONTAINER(widget))
        gtk_container_foreach(GTK_CONTAINER(widget), find_canvas, data);
}

static emacs_value set_trim(emacs_env *env, ptrdiff_t nargs, emacs_value *args, void *data) {
    emacs_value nil = env->intern(env, "nil");
    uintptr_t id = env->extract_integer(env, args[0]);
    ptrdiff_t count = env->vec_size(env, args[1]);
    if (env->non_local_exit_check(env) != emacs_funcall_exit_return) return nil;

    /* Match window-id against live GTK windows, never dereference Lisp input. */
    GList *windows = gtk_window_list_toplevels();
    GtkWidget *canvas = NULL;
    for (GList *w = windows; w; w = w->next)
        if ((uintptr_t)w->data == id) find_canvas(w->data, &canvas);
    g_list_free(windows);
    if (!canvas) return nil;

    Layout *layout = g_malloc(sizeof(Layout) + count * sizeof(Pane));
    layout->count = count;
    for (ptrdiff_t i = 0; i < count; i++) {
        emacs_value pane = env->vec_get(env, args[1], i);
        int fields[6];
        for (int j = 0; j < 6; j++)
            fields[j] = env->extract_integer(env, env->vec_get(env, pane, j));
        if (env->non_local_exit_check(env) != emacs_funcall_exit_return) {
            g_free(layout);
            return nil;
        }
        layout->panes[i] = (Pane){fields[0], fields[1], fields[2], fields[3], fields[4], fields[5]};
    }
    if (!g_object_get_data(G_OBJECT(canvas), "ewm-trim"))
        g_signal_connect_after(canvas, "draw", G_CALLBACK(draw_trim), NULL);
    g_object_set_data_full(G_OBJECT(canvas), "ewm-trim", layout, g_free);
    gtk_widget_queue_draw(canvas);
    return env->intern(env, "t");
}

int emacs_module_init(struct emacs_runtime *runtime) {
    emacs_env *env = runtime->get_environment(runtime);
    emacs_value binding[] = {
        env->intern(env, "ewm-trim-set"),
        env->make_function(env, 2, 2, set_trim,
                           "Set GTK WINDOW-ID's PANES: [left top right bottom radius ring].", NULL)
    };
    env->funcall(env, env->intern(env, "fset"), 2, binding);
    return env->non_local_exit_check(env) != emacs_funcall_exit_return;
}
