import Gio from "gi://Gio";
import GLib from "gi://GLib";

const schema = "org.gnome.shell";
const uuid = "recall-focus@recall.local";
const record = GLib.getenv("WORKBENCH_RECORDS") + "/extension";
const key = "enabled-extensions";

function configure(settings) {
    const enabled = settings.get_strv(key);
    if (ARGV[0] === "install") {
        if (enabled.includes(uuid) || settings.get_strv("disabled-extensions").includes(uuid)) {
            return;
        }

        // Record ownership before writing so an interrupted install can be cleaned up.
        GLib.file_set_contents(record, uuid);
        enabled.push(uuid);
    } else {
        if (!GLib.file_test(record, GLib.FileTest.EXISTS) || !enabled.includes(uuid)) {
            return;
        }
        enabled.splice(enabled.indexOf(uuid), 1);
    }

    if (!settings.set_strv(key, enabled)) {
        throw new Error("Cannot change the enabled GNOME extensions");
    }
    Gio.Settings.sync();
}

if (Gio.SettingsSchemaSource.get_default()?.lookup(schema, true)) {
    configure(new Gio.Settings({ schema_id: schema }));
}
