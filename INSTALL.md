# Maccy — персональная офлайн-сборка

Сборка Maccy из ветки `personal` с полным удалением сетевых и сторонних механизмов автообновления и отзывов, собираемая через GitHub Actions и локально подписываемая вашим личным сертификатом.

## Установка и обновление

Выполните в Терминале:

```bash
curl -fsSL https://raw.githubusercontent.com/amkulikov/Maccy/personal/scripts/install_personal.sh | bash
```

Что делает скрипт:
1. Скачивает последний релиз `Maccy.zip` из `amkulikov/Maccy` и распаковывает `Maccy.app`.
2. Снимает карантин и расширенные атрибуты (`xattr -cr`).
3. Переиспользует существующий (или создаёт новый 10-летний самоподписанный) сертификат подписи кода **`Personal macOS Local`** в `~/Library/Keychains/login.keychain-db` (имя можно переопределить через переменную `LOCAL_CODESIGN_CERT`). При первом создании macOS запросит пароль входа или Touch ID для добавления сертификата в доверенные.
4. Подписывает `Maccy.app` с Hardened Runtime и чистым `Maccy.entitlements`, проверяет подпись (`codesign --verify --deep --strict`).
5. Останавливает запущенный Maccy, заменяет `/Applications/Maccy.app` и запускает обновлённое приложение.

## Что удалено и как обеспечена офлайн-изоляция

- **Sparkle (автообновление)** — полностью удалён:
  - удалена SPM-зависимость `Sparkle` и фреймворк из `Maccy.xcodeproj`;
  - удалён `Maccy/SoftwareUpdater.swift`, инициализация `SPUUpdater` в `AppDelegate.swift` и элементы управления обновлениями в `GeneralSettingsPane.swift`;
  - удалены ключи `SUFeedURL`, `SUEnableDownloaderService`, `SUEnableInstallerLauncherService` из `Maccy/Info.plist` и `appcast.xml` из ресурсов бандла;
  - удалены временные исключения `com.apple.security.temporary-exception.mach-lookup.global-name` (`-spks`, `-spki`) из `Maccy/Maccy.entitlements`.
- **StoreKit (запрос отзывов App Store)** — полностью удалён:
  - удалён `Maccy/AppStoreReview.swift` и неиспользуемые ключи настроек `lastReviewRequestedAt`, `numberOfUsages`.
- **App Sandbox с сетевой изоляцией на уровне ядра macOS**:
  - в `Maccy.entitlements` оставлены только `com.apple.security.app-sandbox = true` и `com.apple.security.files.user-selected.read-only = true`;
  - entitlements `com.apple.security.network.client` и `com.apple.security.network.server` отсутствуют, поэтому ядро macOS блокирует любые исходящие и входящие сетевые соединения процесса на системном уровне.

## Разрешение Accessibility (Универсальный доступ)

Для автоматической вставки (`Paste automatically`) и отправки системных хоткеев Maccy требуется разрешение:

**Системные настройки → Конфиденциальность и безопасность → Универсальный доступ (Accessibility)**

- Поскольку приложение каждый раз подписывается одним и тем же локальным сертификатом (`Personal macOS Local`), macOS сохраняет выданное разрешение между последующими обновлениями персональной сборки.
- **При первом переходе с официальной версии Maccy** (подписанной другим сертификатом) macOS может не принять старую запись TCC: удалите прежний `Maccy` из списка Универсального доступа кнопкой `−`, добавьте `/Applications/Maccy.app` заново и перезапустите приложение.

## Обновление до новой версии upstream

```bash
# Один раз добавить upstream-репозиторий (если ещё не добавлен)
git remote add upstream https://github.com/p0deje/Maccy.git

# Загрузить новые теги upstream
git fetch upstream --tags

# Переключиться на ветку personal и влить новый релизный тег (например, 2.9.0)
git checkout personal
git merge 2.9.0
```

После слияния:
1. Если в `Maccy.xcodeproj/project.pbxproj`, `Info.plist`, `Maccy.entitlements`, `AppDelegate.swift` или `GeneralSettingsPane.swift` возникли конфликты — разрешите их, сохранив удаление Sparkle и StoreKit (и убедившись, что `Package.resolved` не вернулся со ссылкой на Sparkle).
2. Проверьте plist-файлы и убедитесь, что в `Maccy/` нет упоминаний `Sparkle`, `SoftwareUpdater`, `AppStoreReview`, `SUFeedURL`:
   ```bash
   plutil -lint Maccy/Info.plist Maccy/Maccy.entitlements Maccy.xcodeproj/project.pbxproj
   ```
3. Отправьте изменения в свой форк:
   ```bash
   git push origin personal
   ```
4. GitHub Actions (`.github/workflows/build-personal.yml`) автоматически соберёт `Maccy.zip` и опубликует релиз `v<VERSION>-personal`.
5. Установите обновление на Mac одной командой из раздела «Установка и обновление».
