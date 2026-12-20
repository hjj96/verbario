# The Last Thread в App Store: по шагам

Всё, что делается на Mac и в App Store Connect от имени владельца аккаунта. Тексты страницы магазина — в
`listing.md` (по-английски, готовы для вставки), страницы поддержки и приватности — в `site/lastthread/`.

Что уже готово в проекте: имя под иконкой «Last Thread», идентификатор `io.github.hjj96.lastthread`, версия 1.0
(сборка 1), иконка, манифест приватности («ничего не собирает»), `ITSAppUsesNonExemptEncryption = NO`, iPhone и iPad,
только портрет.

## 1. Страницы поддержки и приватности

App Store Connect требует две ссылки: на поддержку и на политику конфиденциальности. Их место — рядом со страницами
Verbario на GitHub Pages (ветка `gh-pages`):

- `https://hjj96.github.io/verbario/lastthread/support.html`
- `https://hjj96.github.io/verbario/lastthread/privacy.html`

Перед публикацией замените `[CONTACT_EMAIL]` в обоих файлах на адрес для писем, затем положите папку `lastthread` в
корень ветки `gh-pages`. Через минуту-две страницы откроются по этим адресам.

## 2. Подпись в Xcode

1. Откройте `niti/native/App/Niti.xcodeproj`.
2. Цель Niti › Signing & Capabilities › Team — выберите свою команду (Automatically manage signing уже включено).
   Xcode сам зарегистрирует идентификатор `io.github.hjj96.lastthread` в аккаунте.
3. Чтобы команда не терялась при пересборке проекта: впишите её ID (developer.apple.com › Account › Membership) в
   `DEVELOPMENT_TEAM` в `niti/native/App/project.yml` и выполните `xcodegen generate` в `niti/native/App`
   (`brew install xcodegen`, если его нет).

Идентификатор можно сменить только до первой загрузки сборки; потом он принадлежит приложению навсегда.

## 3. Проверка на своём телефоне

Подключите iPhone, выберите его вверху окна Xcode и нажмите Run (⌘R). Схема Niti собирает Debug; для честной
проверки скорости — Product › Scheme › Edit Scheme › Run › Build Configuration › Release.

## 4. Запись в App Store Connect

appstoreconnect.apple.com › Apps › «+» › New App:

- Platforms: iOS
- Name: `The Last Thread` (имена в магазине не повторяются; если занято — `The Last Thread: Marionettes`)
- Primary Language: English (U.S.)
- Bundle ID: `io.github.hjj96.lastthread` (появится в списке после шага 2)
- SKU: `lastthread-ios`
- User Access: Full Access

## 5. Сборка в App Store Connect

1. Вверху окна Xcode выберите Any iOS Device (arm64).
2. Product › Archive. Когда архив соберётся, откроется Organizer.
3. Distribute App › App Store Connect › Distribute. Xcode подпишет и загрузит сборку.
4. Через 10–30 минут сборка появится в App Store Connect, во вкладке TestFlight. Поставьте её себе через приложение
   TestFlight и пройдите несколько сцен на телефоне и, если есть, на iPad.

Следующая загрузка требует нового номера сборки: `CURRENT_PROJECT_VERSION` в `project.yml` (2, 3, …), для новой версии
в магазине — `MARKETING_VERSION` (1.0.1, 1.1, …).

## 6. Страница в магазине

Всё по `listing.md`:

- App Information: подзаголовок, категория Games › Puzzle (вторая — Casual), Content Rights.
- Pricing and Availability: цена (покупок внутри игры нет), страны.
- App Privacy: ссылка на политику, затем Get Started › «No, we do not collect data from this app» — Data Not Collected.
- Версия 1.0: снимки экрана, промотекст, описание, ключевые слова, ссылка на поддержку, копирайт.
- Age Rating: на все вопросы — None / No, выйдет 4+.
- Build: выберите загруженную сборку.
- App Review Information: вход не нужен; заметки для проверяющего — из `listing.md`.

## 7. Снимки экрана

Нужны два набора, портрет: iPhone 6.9" (1320 × 2868) и iPad 13" (2064 × 2752) — iPad обязателен, раз игра на нём
работает. Готовые снимки — в артефакте `niti-store-shots` прогона `niti-native` в GitHub Actions (вкладка Actions ›
прогон коммита с пометкой `[store]` в сообщении › Artifacts; GitHub по умолчанию хранит артефакты 90 дней), папки
`iphone` и `ipad`. Снимки идут не в каждом прогоне — это ещё 15–20 минут, пока впервые загружаются два симулятора, —
а только по пометке `[store]` в сообщении коммита (или по Run workflow). Или снять самому на Mac:

```
niti/native/tools/storeshots.sh ~/Desktop/store
```

Скрипт соберёт приложение для симулятора, запустит его на iPhone NN Pro Max и iPad Pro 13-inch и снимет восемь
кадров: титул первой сцены, тьма, хоровод на колесе, рука кукловода, шлюз с водой, мехи, финал, программка. Кадры
сцен — моменты эталонных решений: приложение само проигрывает решение и останавливает мир в нужную долю секунды
(`-NitiDemo solve -NitiHold T`), поэтому снимки одинаковы при каждом запуске. Перед съёмкой приложение один раз
запускается вхолостую (первый запуск на свежем симуляторе медленный), а кадр, оставшийся чёрным, переснимается.
Нужных симуляторов нет — Xcode › Settings › Components (или Window › Devices and Simulators › «+»).

## 8. На проверку

Add for Review › Submit to App Review. Обычно ответ приходит за сутки-двое. После одобрения игра выходит сразу или
по кнопке — как выбрано в Version Release.
