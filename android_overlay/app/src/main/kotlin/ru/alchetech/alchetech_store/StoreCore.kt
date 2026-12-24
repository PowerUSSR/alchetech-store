package ru.alchetech.alchetech_store

// АлХиТех Приложения: вся работа с установкой — здесь, на Kotlin.
// Её вызывают и экран магазина (через MethodChannel), и фоновая проверка
// (UpdateWorker), поэтому обновления ставятся, даже когда магазин закрыт.

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInstaller
import android.content.pm.PackageManager
import android.media.AudioManager
import android.os.Build
import android.os.PowerManager
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale

object StoreCore {
    const val CATALOG_URL =
        "https://chatcoop.a-vago.ru/dl/vw33759ty1ulx9y1gc4p/store/store.json"
    private const val PREFS = "store_native"
    private const val NOTIFY_CHANNEL = "store_install"

    /** Открыт ли сейчас экран магазина (тогда окно подтверждения можно показать сразу). */
    @Volatile
    var isForeground = false

    private val lock = Any()

    private fun now(): String =
        SimpleDateFormat("yyyy-MM-dd HH:mm:ss", Locale.US).format(Date())

    // ---------- настройки (их пишет Flutter в FlutterSharedPreferences) ----------

    private fun flutterPrefs(ctx: Context) =
        ctx.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)

    fun setting(ctx: Context, key: String, def: Boolean): Boolean =
        flutterPrefs(ctx).getBoolean("flutter.$key", def)

    fun channel(ctx: Context): String =
        flutterPrefs(ctx).getString("flutter.channel", "stable") ?: "stable"

    // ---------- состояние для экрана ----------

    fun state(ctx: Context): JSONObject = synchronized(lock) {
        val raw = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString("state", null)
        try {
            if (raw == null) JSONObject() else JSONObject(raw)
        } catch (e: Exception) {
            JSONObject()
        }
    }

    private fun saveState(ctx: Context, s: JSONObject) {
        ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
            .putString("state", s.toString()).apply()
    }

    fun setAppState(
        ctx: Context,
        pkg: String,
        status: String,
        progress: Double,
        build: Long,
        message: String,
    ) = synchronized(lock) {
        val s = state(ctx)
        val apps = s.optJSONObject("apps") ?: JSONObject()
        apps.put(pkg, JSONObject().apply {
            put("status", status)
            put("progress", progress)
            put("build", build)
            put("message", message)
            put("at", now())
        })
        s.put("apps", apps)
        saveState(ctx, s)
    }

    /**
     * Убрать «зависшие» состояния. Пример: магазин обновлял сам себя —
     * Android закрыл его посреди установки, и ответ «установлено» не дошёл.
     * Если нужная сборка уже стоит — считаем установку завершённой.
     * Если скачивание/установка висят дольше 20 минут — сбрасываем.
     */
    fun reconcile(ctx: Context) {
        val apps = state(ctx).optJSONObject("apps") ?: return
        val fmt = SimpleDateFormat("yyyy-MM-dd HH:mm:ss", Locale.US)
        for (pkg in apps.keys().asSequence().toList()) {
            val a = apps.optJSONObject(pkg) ?: continue
            val status = a.optString("status")
            if (status !in listOf("downloading", "installing", "waiting", "pending_user")) continue
            val build = a.optLong("build", 0)
            if (build > 0 && installedBuild(ctx, pkg) >= build) {
                setAppState(ctx, pkg, "done", 1.0, build, "Установлено")
                addHistory(ctx, pkg, build, status != "pending_user")
                continue
            }
            if (status == "downloading" || status == "installing") {
                val at = try { fmt.parse(a.optString("at"))?.time ?: 0L } catch (e: Exception) { 0L }
                if (System.currentTimeMillis() - at > 20 * 60 * 1000L) {
                    setAppState(ctx, pkg, "error", 0.0, build, "Прервано. Нажмите «Обновить»")
                }
            }
        }
    }

    /** Идёт ли уже скачивание или установка этой программы (не старше 10 минут). */
    private fun inProgress(ctx: Context, pkg: String): Boolean {
        val a = state(ctx).optJSONObject("apps")?.optJSONObject(pkg) ?: return false
        if (pkg in downloadingNow) return true
        if (a.optString("status") != "installing") return false
        val at = try {
            SimpleDateFormat("yyyy-MM-dd HH:mm:ss", Locale.US).parse(a.optString("at"))?.time ?: 0L
        } catch (e: Exception) { 0L }
        return System.currentTimeMillis() - at < 10 * 60 * 1000L
    }

    fun appStatus(ctx: Context, pkg: String): String =
        state(ctx).optJSONObject("apps")?.optJSONObject(pkg)?.optString("status") ?: ""

    fun addHistory(ctx: Context, pkg: String, build: Long, silent: Boolean) = synchronized(lock) {
        val s = state(ctx)
        val list = s.optJSONArray("history") ?: JSONArray()
        // Одна и та же установка могла прийти дважды — второй раз не пишем.
        for (i in 0 until list.length()) {
            val h = list.optJSONObject(i) ?: continue
            if (h.optString("package") == pkg && h.optLong("build") == build) return@synchronized
        }
        val item = JSONObject().apply {
            put("at", now())
            put("package", pkg)
            put("build", build)
            put("silent", silent)
        }
        val out = JSONArray().put(item)
        for (i in 0 until minOf(list.length(), 29)) out.put(list.get(i))
        s.put("history", out)
        saveState(ctx, s)
    }

    fun logError(ctx: Context, area: String, e: Throwable) = logError(ctx, area, e.toString())

    fun logError(ctx: Context, area: String, text: String) = synchronized(lock) {
        val s = state(ctx)
        val list = s.optJSONArray("errors") ?: JSONArray()
        val out = JSONArray().put(JSONObject().apply {
            put("at", now())
            put("area", area)
            put("text", text.take(400))
        })
        for (i in 0 until minOf(list.length(), 14)) out.put(list.get(i))
        s.put("errors", out)
        saveState(ctx, s)
    }

    private fun markCheck(ctx: Context) = synchronized(lock) {
        val s = state(ctx)
        s.put("lastCheck", now())
        // Время последних проверок: видно, как часто Android нас будит.
        val old = s.optJSONArray("checks") ?: JSONArray()
        val checks = JSONArray().put(System.currentTimeMillis() / 1000)
        for (i in 0 until minOf(old.length(), 29)) checks.put(old.get(i))
        s.put("checks", checks)
        saveState(ctx, s)
    }

    // ---------- что установлено ----------

    /** Номер сборки установленной программы, или -1, если её нет. */
    fun installedBuild(ctx: Context, pkg: String): Long = try {
        val info = ctx.packageManager.getPackageInfo(pkg, 0)
        if (Build.VERSION.SDK_INT >= 28) info.longVersionCode
        else @Suppress("DEPRECATION") info.versionCode.toLong()
    } catch (e: PackageManager.NameNotFoundException) {
        -1L
    }

    // ---------- проверка и установка ----------

    private fun httpGet(url: String): String {
        val c = URL(url).openConnection() as HttpURLConnection
        c.connectTimeout = 15000
        c.readTimeout = 20000
        c.setRequestProperty("Cache-Control", "no-cache")
        try {
            if (c.responseCode != 200) throw Exception("HTTP ${c.responseCode} для $url")
            return c.inputStream.bufferedReader().use { it.readText() }
        } finally {
            c.disconnect()
        }
    }

    fun fetchCatalog(): JSONObject = JSONObject(httpGet(CATALOG_URL))

    /** Телефоном сейчас пользуются: экран включён или идёт разговор. */
    private fun isBusy(ctx: Context): Boolean {
        val audio = ctx.getSystemService(Context.AUDIO_SERVICE) as AudioManager
        val inCall = audio.mode == AudioManager.MODE_IN_CALL ||
            audio.mode == AudioManager.MODE_IN_COMMUNICATION ||
            audio.mode == AudioManager.MODE_RINGTONE
        val power = ctx.getSystemService(Context.POWER_SERVICE) as PowerManager
        return inCall || power.isInteractive
    }

    /**
     * Дождаться, пока телефоном перестанут пользоваться: 30 секунд подряд
     * экран выключен и нет разговора. Раньше при включённом экране установка
     * откладывалась до следующей проверки, то есть на час и больше.
     * Android даёт фоновой задаче 10 минут, поэтому ждём не дольше [deadline].
     */
    private fun waitUntilIdle(ctx: Context, deadline: Long): Boolean {
        var free = 0
        while (true) {
            free = if (isBusy(ctx)) 0 else free + 1
            if (free > 3) return true
            if (System.currentTimeMillis() > deadline) return false
            Thread.sleep(10_000)
        }
    }

    private fun isNight(): Boolean {
        val h = Calendar.getInstance().get(Calendar.HOUR_OF_DAY)
        return h in 2..4
    }

    /**
     * Проверить каталог и обновить программы.
     * manual = true — человек нажал кнопку: ставим сразу, без ожидания.
     * onlyPkg — поставить/обновить одну программу (кнопка на её странице).
     * Возвращает true, если обновление скачано, но ждёт, пока телефон освободится.
     */
    fun check(ctx: Context, manual: Boolean, onlyPkg: String?): Boolean {
        val deadline = System.currentTimeMillis() + 8 * 60 * 1000L
        var waiting = false
        reconcile(ctx)
        if (!manual && !setting(ctx, "auto_update", true)) return false
        val catalog = try {
            fetchCatalog()
        } catch (e: Exception) {
            logError(ctx, "catalog", e)
            throw CatalogException(e)
        }
        markCheck(ctx)
        val apps = catalog.optJSONArray("apps") ?: return false
        val ch = channel(ctx)
        // Сам магазин обновляем последним: после его установки процесс перезапустится.
        val ordered = (0 until apps.length()).map { apps.getJSONObject(it) }
            .sortedBy { if (it.optString("package") == ctx.packageName) 1 else 0 }

        for (app in ordered) {
            val pkg = app.optString("package")
            if (pkg.isEmpty() || app.optBoolean("comingSoon")) continue
            if (onlyPkg != null && pkg != onlyPkg) continue
            val channels = app.optJSONObject("channels") ?: continue
            val rel = channels.optJSONObject(ch) ?: channels.optJSONObject("stable") ?: continue
            val build = rel.optLong("build", 0)
            val installed = installedBuild(ctx, pkg)
            val needed = if (installed < 0) manual && onlyPkg == pkg else installed < build
            if (!needed) continue
            if (inProgress(ctx, pkg)) continue
            if (!manual && setting(ctx, "night_only", false) && !isNight()) continue
            // Эту же программу уже качает другая проверка.
            if (!downloadingNow.add(pkg)) continue
            try {
                val file = download(ctx, pkg, rel)
                if (!manual) {
                    setAppState(ctx, pkg, "waiting", 1.0, build,
                        "Скачано. Установится, когда телефон не используется")
                    downloadingNow.remove(pkg)
                    if (!waitUntilIdle(ctx, deadline)) {
                        waiting = true
                        continue
                    }
                    // Пока ждали, человек мог нажать «Обновить» сам.
                    if (installedBuild(ctx, pkg) >= build || inProgress(ctx, pkg)) continue
                }
                install(ctx, file, pkg, build)
            } catch (e: Exception) {
                setAppState(ctx, pkg, "error", 0.0, build, e.message ?: e.toString())
                logError(ctx, "install:$pkg", e)
            } finally {
                downloadingNow.remove(pkg)
            }
        }
        return waiting
    }

    /** Нет связи с каталогом: в журнал уже записано, второй раз не нужно. */
    class CatalogException(cause: Exception) : Exception(cause)

    private fun downloadsDir(ctx: Context): File = File(ctx.cacheDir, "apk").apply { mkdirs() }

    fun downloadsSize(ctx: Context): Long =
        downloadsDir(ctx).listFiles()?.sumOf { it.length() } ?: 0L

    fun clearDownloads(ctx: Context): Long {
        val size = downloadsSize(ctx)
        downloadsDir(ctx).listFiles()?.forEach { it.delete() }
        return size
    }

    private fun sha256(file: File): String {
        val md = MessageDigest.getInstance("SHA-256")
        file.inputStream().use { input ->
            val buf = ByteArray(1 shl 16)
            while (true) {
                val n = input.read(buf)
                if (n <= 0) break
                md.update(buf, 0, n)
            }
        }
        return md.digest().joinToString("") { "%02x".format(it) }
    }

    // Что скачивается прямо сейчас. Живёт в памяти: если Android закрыл магазин
    // посреди скачивания, список пуст — и видно, что полоска стоит впустую.
    private val downloadingNow = java.util.Collections.synchronizedSet(HashSet<String>())

    /**
     * Скачать APK. Связь оборвалась — продолжаем с того же места, а не сначала:
     * до пяти попыток сразу, а потом при следующем запуске.
     */
    private fun download(ctx: Context, pkg: String, rel: JSONObject): File {
        val build = rel.optLong("build", 0)
        val expected = rel.optString("sha256").lowercase()
        val file = File(downloadsDir(ctx), "$pkg-$build.apk")
        if (file.exists() && expected.isNotEmpty() && sha256(file) == expected) return file

        val part = File(downloadsDir(ctx), "$pkg-$build.part")
        // Старые скачанные версии этой программы больше не нужны.
        downloadsDir(ctx).listFiles()
            ?.filter { it.name.startsWith("$pkg-") && it != part }
            ?.forEach { it.delete() }

        var attempt = 1
        while (true) {
            try {
                downloadPart(ctx, pkg, rel, part)
                break
            } catch (e: java.io.IOException) {
                if (attempt >= 5) throw e
                attempt++
                setAppState(ctx, pkg, "downloading", progress(part, rel), build, "Связь прервалась, продолжаю…")
                Thread.sleep(3000)
            }
        }
        if (expected.isNotEmpty() && sha256(part) != expected) {
            part.delete()
            throw Exception("Файл скачался с ошибкой (не совпала контрольная сумма)")
        }
        if (!part.renameTo(file)) throw Exception("Не удалось сохранить файл")
        return file
    }

    private fun progress(part: File, rel: JSONObject): Double {
        val total = rel.optLong("size", 0L)
        return if (total > 0) (part.length().toDouble() / total).coerceIn(0.0, 1.0) else 0.0
    }

    private fun downloadPart(ctx: Context, pkg: String, rel: JSONObject, part: File) {
        val build = rel.optLong("build", 0)
        val total = rel.optLong("size", 0L)
        if (total > 0 && part.length() > total) part.delete()
        var got = part.length()
        if (total > 0 && got == total) return
        setAppState(ctx, pkg, "downloading", progress(part, rel), build, "Скачивается")
        val c = URL(rel.getString("url")).openConnection() as HttpURLConnection
        c.connectTimeout = 15000
        c.readTimeout = 30000
        // Без сжатия, иначе размер и место продолжения не совпадут.
        c.setRequestProperty("Accept-Encoding", "identity")
        if (got > 0) c.setRequestProperty("Range", "bytes=$got-")
        try {
            val code = c.responseCode
            // Сервер отдал файл целиком — начинаем сначала.
            if (code == 200) got = 0L
            else if (code == 416) {
                part.delete()
                throw java.io.IOException("Сервер не смог продолжить скачивание")
            } else if (code != 206) throw Exception("HTTP $code при скачивании")
            var savedAt = 0L
            c.inputStream.use { input ->
                java.io.FileOutputStream(part, got > 0).use { out ->
                    val buf = ByteArray(1 shl 16)
                    while (true) {
                        val n = input.read(buf)
                        if (n <= 0) break
                        out.write(buf, 0, n)
                        got += n
                        val now = System.currentTimeMillis()
                        if (total > 0 && now - savedAt > 700) {
                            savedAt = now
                            setAppState(ctx, pkg, "downloading", got.toDouble() / total, build,
                                "Скачано ${got / 1_000_000} из ${total / 1_000_000} МБ")
                        }
                    }
                }
            }
            if (total > 0 && got < total) throw java.io.IOException("Скачалось не полностью")
        } finally {
            c.disconnect()
        }
    }

    /**
     * Полоска «Скачивается» без самого скачивания: магазин закрыли посреди
     * дела. Снимаем её сразу, чтобы снова появилась кнопка «Обновить».
     */
    fun clearStuckDownloads(ctx: Context) = synchronized(lock) {
        val apps = state(ctx).optJSONObject("apps") ?: return@synchronized
        for (pkg in apps.keys().asSequence().toList()) {
            val a = apps.optJSONObject(pkg) ?: continue
            if (a.optString("status") != "downloading" || pkg in downloadingNow) continue
            setAppState(ctx, pkg, "error", 0.0, a.optLong("build", 0),
                "Скачивание прервалось. Нажмите «Обновить» — продолжится с того же места")
        }
    }

    fun install(ctx: Context, file: File, pkg: String, build: Long) {
        setAppState(ctx, pkg, "installing", 1.0, build, "Устанавливается")
        val installer = ctx.packageManager.packageInstaller
        val params = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL)
        params.setAppPackageName(pkg)
        if (Build.VERSION.SDK_INT >= 31) {
            // Без окна «Установить?», если магазин — установщик этой программы.
            params.setRequireUserAction(PackageInstaller.SessionParams.USER_ACTION_NOT_REQUIRED)
        }
        val id = installer.createSession(params)
        installer.openSession(id).use { session ->
            file.inputStream().use { input ->
                session.openWrite("base.apk", 0, file.length()).use { out ->
                    input.copyTo(out)
                    session.fsync(out)
                }
            }
            val intent = Intent(ctx, InstallReceiver::class.java)
                .putExtra("pkg", pkg)
                .putExtra("build", build)
                .putExtra("file", file.absolutePath)
            var flags = PendingIntent.FLAG_UPDATE_CURRENT
            if (Build.VERSION.SDK_INT >= 31) flags = flags or PendingIntent.FLAG_MUTABLE
            val pi = PendingIntent.getBroadcast(ctx, id, intent, flags)
            session.commit(pi.intentSender)
        }
    }

    /** Android всё-таки просит подтвердить: уведомление «Нажмите, чтобы установить». */
    fun notifyConfirm(ctx: Context, pkg: String, confirm: Intent) {
        val nm = ctx.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= 26) {
            nm.createNotificationChannel(
                NotificationChannel(NOTIFY_CHANNEL, "Установка обновлений",
                    NotificationManager.IMPORTANCE_HIGH)
            )
        }
        confirm.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        val pi = PendingIntent.getActivity(ctx, pkg.hashCode(), confirm,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val name = when (pkg) {
            "ru.alchetech.chat" -> "АлХиТех Чат"
            ctx.packageName -> "АлХиТех Приложения"
            else -> pkg
        }
        val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(ctx, NOTIFY_CHANNEL)
        else @Suppress("DEPRECATION") Notification.Builder(ctx)
        val n = builder
            .setSmallIcon(android.R.drawable.stat_sys_download_done)
            .setContentTitle("Обновление готово: $name")
            .setContentText("Нажмите, чтобы установить")
            .setContentIntent(pi)
            .setAutoCancel(true)
            .build()
        nm.notify(pkg.hashCode(), n)
    }
}
