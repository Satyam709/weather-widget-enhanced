/*
 * Persists downloaded weather per applet so the widget shows the last known
 * forecast immediately after login/restart, even before the network is up.
 *
 * The original implementation depended on a C++ plugin
 * (org.kde.private.weatherWidget) that is not shipped any more, so nothing was
 * ever saved. This stores the cache in ~/.cache/weather.widget.plus.enhanced/.
 */
import QtQuick
import QtCore

Item {
    id: weatherCache

    property var cacheId

    Settings {
        id: store
        location: StandardPaths.writableLocation(StandardPaths.GenericCacheLocation) + "/weather.widget.plus.enhanced/cache.ini"
        category: "applet-" + weatherCache.cacheId
    }

    function writeCache(cacheContent) {
        store.setValue("content", cacheContent)
        store.sync()
    }

    function readCache() {
        var v = store.value("content", "")
        return (typeof v === "string") ? v : ""
    }
}
