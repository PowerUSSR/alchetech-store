# АлХиТех Приложения: WorkManager хранит задачи в базе Room и создаёт её
# через рефлексию. Без этих правил R8 вырезает конструктор, и магазин
# падает при запуске (NoSuchMethodException: WorkDatabase_Impl.<init>).
-keep class * extends androidx.room.RoomDatabase { <init>(); }
-keep class androidx.work.impl.WorkDatabase_Impl { *; }
-keep class * extends androidx.work.ListenableWorker {
    public <init>(android.content.Context, androidx.work.WorkerParameters);
}
-keep class ru.alchetech.alchetech_store.** { *; }
