# АлХиТех Приложения

Магазин программ компании ООО НПП «АлХиТех» для Android: ставит и сам обновляет
«АлХиТех Чат», позже — «Склад».

- `lib/` — экраны (Flutter)
- `android_overlay/` — установка через PackageInstaller, фоновая проверка раз в час (Kotlin)
- `server/` — каталог на сервере: `store.py` и `install.sh`
- сборка — GitHub Actions, релиз `store-latest`

Секреты репозитория: `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD` (те же, что у чата).
