package ru.alchetech.alchetech_store

// Технический отчёт магазина из фона. Раньше он уходил, только когда человек
// открывал магазин, и было не видно, обновился ли телефон сам.
// Без личных данных: модель, версии программ компании, разрешения, ошибки.

import android.Manifest
import android.app.usage.UsageStatsManager
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.os.PowerManager
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.util.UUID

object StoreReport {
    private const val URL_REPORT = "https://chatcoop.a-vago.ru/av/v1/store-report"
    // Не секрет: только отличает магазин от случайных запросов.
    private const val KEY = "alchetech-store-v1"
    private val PACKAGES = listOf("ru.alchetech.chat", "ru.alchetech.warehouse")

    private fun prefs(ctx: Context) =
        ctx.getSharedPreferences("store_native", Context.MODE_PRIVATE)

    /** Раз в сутки и сразу после того, как сменилась версия любой программы. */
    fun sendIfDue(ctx: Context) {
        if (!StoreCore.setting(ctx, "report_enabled", true)) return
        val p = prefs(ctx)
        val builds = JSONObject()
        for (pkg in PACKAGES + ctx.packageName) builds.put(pkg, StoreCore.installedBuild(ctx, pkg))
        val now = System.currentTimeMillis()
        val isFresh = now - p.getLong("report_at", 0L) < 20 * 3600 * 1000L
        if (isFresh && p.getString("report_builds", "") == builds.toString()) return
        try {
            send(collect(ctx, builds))
            p.edit().putLong("report_at", now).putString("report_builds", builds.toString()).apply()
        } catch (e: Exception) {
            // Отчёт — не главное: не дошёл сейчас, уйдёт при следующей проверке.
        }
    }

    private fun collect(ctx: Context, builds: JSONObject): JSONObject {
        val state = StoreCore.state(ctx)
        val power = ctx.getSystemService(Context.POWER_SERVICE) as PowerManager
        return JSONObject().apply {
            put("user", "store")
            put("deviceId", deviceId(ctx))
            put("platform", "android")
            put("reason", "background")
            put("device", JSONObject().apply {
                put("manufacturer", Build.MANUFACTURER)
                put("brand", Build.BRAND)
                put("model", Build.MODEL)
                put("os", "Android ${Build.VERSION.RELEASE}")
                put("sdk", Build.VERSION.SDK_INT)
                put("rom", Build.DISPLAY)
            })
            put("app", JSONObject().put("name", "АлХиТех Приложения"))
            put("installed", builds)
            put("permissions", JSONObject().apply {
                put("installApps", Build.VERSION.SDK_INT < 26 || ctx.packageManager.canRequestPackageInstalls())
                put("notifications", Build.VERSION.SDK_INT < 33 ||
                    ctx.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
                    PackageManager.PERMISSION_GRANTED)
                put("battery", power.isIgnoringBatteryOptimizations(ctx.packageName))
            })
            put("settings", JSONObject().apply {
                put("auto_update", StoreCore.setting(ctx, "auto_update", true))
                put("wifi_only", StoreCore.setting(ctx, "wifi_only", false))
                put("night_only", StoreCore.setting(ctx, "night_only", false))
                put("channel", StoreCore.channel(ctx))
            })
            if (Build.VERSION.SDK_INT >= 28) {
                val usage = ctx.getSystemService(Context.USAGE_STATS_SERVICE) as? UsageStatsManager
                if (usage != null) put("bucket", usage.appStandbyBucket)
            }
            put("lastCheck", state.opt("lastCheck"))
            put("checks", state.optJSONArray("checks") ?: JSONArray())
            put("appStates", state.optJSONObject("apps") ?: JSONObject())
            put("history", state.optJSONArray("history") ?: JSONArray())
            put("errors", state.optJSONArray("errors") ?: JSONArray())
        }
    }

    // Тот же номер, что использует экран магазина: иначе один телефон был бы
    // в списке дважды.
    private fun deviceId(ctx: Context): String {
        val p = ctx.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        p.getString("flutter.device_id", null)?.let { return it }
        val id = UUID.randomUUID().toString().replace("-", "").take(16)
        p.edit().putString("flutter.device_id", id).apply()
        return id
    }

    private fun send(report: JSONObject) {
        val c = URL(URL_REPORT).openConnection() as HttpURLConnection
        c.connectTimeout = 10000
        c.readTimeout = 10000
        c.requestMethod = "POST"
        c.doOutput = true
        c.setRequestProperty("X-Store-Key", KEY)
        c.setRequestProperty("Content-Type", "application/json")
        try {
            c.outputStream.use { it.write(report.toString().toByteArray(Charsets.UTF_8)) }
            if (c.responseCode != 200) throw Exception("HTTP ${c.responseCode}")
        } finally {
            c.disconnect()
        }
    }
}
