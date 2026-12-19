package ru.alchetech.alchetech_store

// Android сообщает сюда, чем закончилась установка.

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInstaller
import android.os.Build
import java.io.File

class InstallReceiver : BroadcastReceiver() {
    override fun onReceive(ctx: Context, intent: Intent) {
        val status = intent.getIntExtra(PackageInstaller.EXTRA_STATUS, -999)
        val pkg = intent.getStringExtra("pkg") ?: return
        val build = intent.getLongExtra("build", 0L)
        val path = intent.getStringExtra("file")

        when (status) {
            PackageInstaller.STATUS_PENDING_USER_ACTION -> {
                val confirm: Intent? = if (Build.VERSION.SDK_INT >= 33) {
                    intent.getParcelableExtra(Intent.EXTRA_INTENT, Intent::class.java)
                } else {
                    @Suppress("DEPRECATION")
                    intent.getParcelableExtra(Intent.EXTRA_INTENT)
                }
                StoreCore.setAppState(ctx, pkg, "pending_user", 1.0, build,
                    "Нужно подтвердить установку")
                if (confirm == null) return
                if (StoreCore.isForeground) {
                    try {
                        confirm.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        ctx.startActivity(confirm)
                        return
                    } catch (e: Exception) {
                        StoreCore.logError(ctx, "confirm", e)
                    }
                }
                StoreCore.notifyConfirm(ctx, pkg, confirm)
            }
            PackageInstaller.STATUS_SUCCESS -> {
                val silent = StoreCore.appStatus(ctx, pkg) != "pending_user"
                StoreCore.setAppState(ctx, pkg, "done", 1.0, build, "Установлено")
                StoreCore.addHistory(ctx, pkg, build, silent)
                if (path != null) File(path).delete()
            }
            else -> {
                val msg = intent.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE)
                    ?: "код $status"
                val text = if (status == PackageInstaller.STATUS_FAILURE_ABORTED)
                    "Установка отменена" else "Не удалось установить: $msg"
                StoreCore.setAppState(ctx, pkg, "error", 0.0, build, text)
                StoreCore.logError(ctx, "install:$pkg", text)
            }
        }
    }
}
