package ru.alchetech.alchetech_store

// Фоновая проверка обновлений: Android запускает её примерно раз в час,
// даже когда магазин закрыт и телефон перезагружали.

import android.content.Context
import androidx.work.BackoffPolicy
import androidx.work.Constraints
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.ExistingWorkPolicy
import androidx.work.NetworkType
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.Worker
import androidx.work.WorkerParameters
import androidx.work.workDataOf
import java.util.concurrent.TimeUnit

class UpdateWorker(ctx: Context, params: WorkerParameters) : Worker(ctx, params) {
    override fun doWork(): Result {
        val manual = inputData.getBoolean("manual", false)
        val pkg = inputData.getString("pkg")
        val isRetry = inputData.getBoolean("retry", false)
        return try {
            val waiting = StoreCore.check(applicationContext, manual, pkg)
            StoreReport.sendIfDue(applicationContext)
            when {
                !waiting -> Result.success()
                isRetry -> Result.retry()
                else -> {
                    retrySoon(applicationContext)
                    Result.success()
                }
            }
        } catch (e: Exception) {
            if (e !is StoreCore.CatalogException) {
                StoreCore.logError(applicationContext, "worker", e)
            }
            if (manual) Result.failure() else Result.retry()
        }
    }

    companion object {
        private const val PERIODIC = "store-auto"
        private const val NOW = "store-now"
        private const val RETRY = "store-retry"

        /** Телефоном всё время пользовались: попробовать ещё через 15 минут. */
        private fun retrySoon(ctx: Context) {
            val req = OneTimeWorkRequestBuilder<UpdateWorker>()
                .setInitialDelay(15, TimeUnit.MINUTES)
                .setBackoffCriteria(BackoffPolicy.LINEAR, 15, TimeUnit.MINUTES)
                .setInputData(workDataOf("retry" to true))
                .build()
            WorkManager.getInstance(ctx).enqueueUniqueWork(RETRY, ExistingWorkPolicy.KEEP, req)
        }

        fun schedule(ctx: Context) {
            val wm = WorkManager.getInstance(ctx)
            if (!StoreCore.setting(ctx, "auto_update", true)) {
                wm.cancelUniqueWork(PERIODIC)
                wm.cancelUniqueWork(RETRY)
                return
            }
            val wifiOnly = StoreCore.setting(ctx, "wifi_only", false)
            val constraints = Constraints.Builder()
                .setRequiredNetworkType(if (wifiOnly) NetworkType.UNMETERED else NetworkType.CONNECTED)
                .build()
            val req = PeriodicWorkRequestBuilder<UpdateWorker>(1, TimeUnit.HOURS)
                .setConstraints(constraints)
                .build()
            wm.enqueueUniquePeriodicWork(PERIODIC, ExistingPeriodicWorkPolicy.UPDATE, req)
        }

        fun runNow(ctx: Context, pkg: String?) {
            val req = OneTimeWorkRequestBuilder<UpdateWorker>()
                .setConstraints(
                    Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build()
                )
                .setInputData(workDataOf("manual" to true, "pkg" to pkg))
                .build()
            WorkManager.getInstance(ctx).enqueueUniqueWork(NOW, ExistingWorkPolicy.REPLACE, req)
        }
    }
}
