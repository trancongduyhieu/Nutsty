pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import "."

QtObject {
    id: fonts

    readonly property var builtins: ["Inter", "Be Vietnam Pro", "Nunito", "Lora", "Playfair Display", "Instrument Serif", "Patrick Hand"]
    readonly property FontLoader serif: FontLoader { source: "../assets/fonts/InstrumentSerif-Regular.ttf" }
    readonly property FontLoader serifItalic: FontLoader { source: "../assets/fonts/InstrumentSerif-Italic.ttf" }
    readonly property FontLoader playfair: FontLoader { source: "../assets/fonts/PlayfairDisplay.ttf" }
    readonly property FontLoader hand: FontLoader { source: "../assets/fonts/PatrickHand-Regular.ttf" }

    readonly property Instantiator additionalFaces: Instantiator {
        model: ["BeVietnamPro-Regular", "BeVietnamPro-Italic", "BeVietnamPro-Light", "BeVietnamPro-LightItalic",
                "BeVietnamPro-SemiBold", "BeVietnamPro-Bold", "BeVietnamPro-BoldItalic",
                "Lora", "Lora-Italic", "Nunito", "Nunito-Italic"]
        delegate: FontLoader {
            required property string modelData
            source: "../assets/fonts/" + modelData + ".ttf"
        }
    }

    // Missing role fields inherit the global choice. An explicit normal weight overrides it.
    property var roles: ({})
    property var files: []
    property var loaded: ({})
    readonly property var settings: ({ roles: roles, files: files })
    signal edited()
    signal importFinished(bool success)
    property string pendingRole: ""
    readonly property FontLoader probe: FontLoader {
        onStatusChanged: {
            if (!fonts.pendingRole || (status !== FontLoader.Ready && status !== FontLoader.Error)) return;
            const role = fonts.pendingRole;
            fonts.pendingRole = "";
            if (status === FontLoader.Ready && name) {
                const path = source.toString();
                if (!fonts.files.includes(path)) fonts.files = fonts.files.concat([path]);
                fonts.choose(role, path);
                fonts.importFinished(true);
            } else {
                fonts.importFinished(false);
            }
        }
    }
    readonly property Instantiator imported: Instantiator {
        model: fonts.files
        delegate: FontLoader {
            required property string modelData
            source: modelData
            onStatusChanged: {
                if (status === FontLoader.Ready && name) {
                    const next = Object.assign({}, fonts.loaded);
                    next[modelData] = name;
                    fonts.loaded = next;
                }
            }
        }
    }

    function restore(data) {
        if (!data || typeof data !== "object") return;
        const paths = Array.isArray(data.files) ? data.files.filter(p => typeof p === "string"
            && /^file:\/\/\/.*\/fonts\/[a-f0-9]{64}\.(ttf|otf)$/.test(p)) : [];
        if (JSON.stringify(files) !== JSON.stringify(paths)) {
            loaded = {};
            files = paths;
        }
        const nextRoles = data.roles && typeof data.roles === "object" ? data.roles : {};
        if (JSON.stringify(roles) !== JSON.stringify(nextRoles)) roles = nextRoles;
    }
    function importFile(role, path) {
        if (!path) { importFinished(false); return; }
        probe.source = "";
        pendingRole = role;
        probe.source = path;
    }
    function selected(role) {
        return (roles[role] || {}).face || (role === "global" ? "Inter" : "");
    }
    function familyFor(role) {
        const face = selected(role) || selected("global");
        return builtins.includes(face) ? face : (files.includes(face) && loaded[face]) || "Inter";
    }
    function fontLabel(role) {
        return familyFor(role) + (selected(role) ? "" : I18n.tr(" · Theo phông chung", " · Global"));
    }
    function canStyle(role, style) {
        const family = familyFor(role);
        if (family === "Instrument Serif") return style === "italic";
        if (family === "Patrick Hand") return false;
        if (family === "Playfair Display") return style === "bold";
        return ["Inter", "Be Vietnam Pro", "Nunito"].includes(family) || style !== "light";
    }
    function styleOn(role, style) {
        if (!canStyle(role, style)) return false;
        const local = roles[role] || {};
        const base = selected(role) ? {} : (roles.global || {});
        if (style === "italic") return Boolean(local.italic ?? base.italic);
        return (local.weight || base.weight) === style;
    }
    function textFont(role, size, defaultWeight = Font.Normal, spacing = 0) {
        let weight = defaultWeight;
        if (!canStyle(role, "bold")) weight = Font.Normal;
        else if (styleOn(role, "bold")) weight = Font.Bold;
        else if (styleOn(role, "light")) weight = Font.Light;
        else if ((roles[role] || {}).weight === "normal") weight = Font.Normal;
        return Qt.font({ family: familyFor(role), pixelSize: size, letterSpacing: spacing,
                         italic: styleOn(role, "italic"), weight: weight });
    }
    function update(role, config) {
        const next = Object.assign({}, roles);
        if (config) next[role] = config;
        else delete next[role];
        roles = next;
        edited();
    }
    function toggleStyle(role, style) {
        const config = Object.assign({}, roles[role]);
        if (style === "italic") config.italic = !styleOn(role, style);
        else if (!styleOn(role, style)) config.weight = style;
        else if (!selected(role) && (roles.global || {}).weight) config.weight = "normal";
        else delete config.weight;
        update(role, config);
    }
    function choose(role, face) {
        if (selected(role) !== face) update(role, face ? { face: face } : null);
    }
    function resetFont(role) { update(role, null); }
}
