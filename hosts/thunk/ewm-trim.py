"""Paint EWM split corners and focus rings, never accepting input."""

import json
import math
import sys

import cairo
import gi

gi.require_version("Gdk", "3.0")
gi.require_version("Gtk", "3.0")
gi.require_version("GtkLayerShell", "0.1")
from gi.repository import Gdk, GLib, Gtk, GtkLayerShell as Layer


class Trim(Gtk.Window):
    def __init__(self, monitor):
        super().__init__()
        self.set_visual(self.get_screen().get_rgba_visual())
        self.set_app_paintable(True)
        Layer.init_for_window(self)
        Layer.set_namespace(self, "ewm-trim")
        Layer.set_monitor(self, monitor)
        # Honor the panel's exclusive zone and stay below fullscreen clients.
        Layer.set_layer(self, Layer.Layer.TOP)
        for edge in (Layer.Edge.LEFT, Layer.Edge.RIGHT, Layer.Edge.TOP, Layer.Edge.BOTTOM):
            Layer.set_anchor(self, edge, True)
        self.input_shape_combine_region(cairo.Region())
        self.connect("draw", self.paint)

    def paint(self, widget, cr):
        cr.set_operator(cairo.OPERATOR_CLEAR)
        cr.paint()
        cr.set_operator(cairo.OPERATOR_OVER)
        cr.set_fill_rule(cairo.FILL_RULE_EVEN_ODD)
        cr.set_line_width(2)
        for x, y, right, bottom, active in self.panes:
            r = min(11, (right - x) / 2, (bottom - y) / 2)
            cr.new_sub_path()
            cr.arc(right - r, y + r, r, -math.pi / 2, 0)
            cr.arc(right - r, bottom - r, r, 0, math.pi / 2)
            cr.arc(x + r, bottom - r, r, math.pi / 2, math.pi)
            cr.arc(x + r, y + r, r, math.pi, 1.5 * math.pi)
            cr.close_path()
            rounded = cr.copy_path()
            cr.rectangle(x, y, right - x, bottom - y)
            cr.set_source_rgb(0.08, 0.08, 0.13)
            cr.fill()
            cr.append_path(rounded)
            color = (0.73, 0.60, 0.97) if active else (0.23, 0.25, 0.36)
            cr.set_source_rgb(*color)
            cr.stroke()


display = Gdk.Display.get_default()
windows = {}


def update(channel, condition):
    line = channel.readline()
    if not line:
        Gtk.main_quit()
        return False
    outputs = json.loads(line) or {}
    for monitor in list(windows):
        if monitor not in outputs:
            windows.pop(monitor).destroy()
    for i in range(display.get_n_monitors()):
        monitor = display.get_monitor(i)
        geo = monitor.get_geometry()
        key = f"{geo.x},{geo.y}"
        if key in outputs:
            if key not in windows:
                windows[key] = Trim(monitor)
            window = windows[key]
            window.panes = outputs[key]
            window.show()
            window.queue_draw()
    return True


# Keep buffered lines visible to the GLib watch during rapid split changes.
channel = GLib.IOChannel.unix_new(sys.stdin.fileno())
GLib.io_add_watch(channel, GLib.PRIORITY_DEFAULT, GLib.IO_IN | GLib.IO_HUP, update)
Gtk.main()
