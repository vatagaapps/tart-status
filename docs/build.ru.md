# Сборка TartStatus из исходников

[English](build.md) · [README](../README.ru.md) · [Руководство](guide.ru.md)

Требования: Mac на Apple Silicon, macOS 14 или новее, совместимый полный Xcode (16+), XcodeGen и отдельно установленный Tart. Доступность новых функций зависит от версий Tart и macOS.

Для сборки и подписи используйте свою Apple Developer Team с поддержкой App Groups.

1. Откройте Xcode → Settings → Accounts, добавьте свой Apple Account, выберите команду разработчика и при необходимости создайте или установите соответствующий сертификат Apple Development.
2. Клонируйте репозиторий, подготовьте локальную конфигурацию подписи:

```sh
git clone https://github.com/vatagaapps/tart-status.git
cd tart-status
brew install xcodegen
cp Developer.xcconfig.template Developer.xcconfig
```

3. В `Developer.xcconfig` замените `YOUR_TEAM_ID` собственным Team ID, а `TART_PREFIX` — уникальным reverse-DNS идентификатором. Файл игнорируется Git. Не добавляйте учётные данные и материалы подписи в Git.
4. Сгенерируйте и откройте проект:

```sh
xcodegen generate
open TartStatus.xcodeproj
```

5. Проверьте в Xcode автоматическую подпись своей командой для обеих целей: **TartStatus и TartStatusWidget**. Обе должны использовать одинаковую App Group (`TEAMID.<ваш-префикс>.shared`). При необходимости зарегистрируйте и разрешите группу в своей команде. Выберите схему TartStatus и Product → Run. Бесплатная Personal Team может не поддерживать все нужные возможности; используйте подходящее членство Apple Developer для подписанного виджета.
6. Альтернативно соберите из терминала с локальной конфигурацией и откройте результат:

```sh
./build.sh
open build/Build/Products/Release/TartStatus.app
```

Распространяются только исходники. Подпись, профили и нотаризацию бинарников обеспечивает распространяющий их разработчик.

Для локальной тестовой сборки ad hoc (не для распространения):

```sh
./build-local.sh "$HOME/Desktop/TartStatus-local-1.2.0-alpha.5"
```

Откройте приложение и найдите его значок в строке меню. Добавьте виджет через «Изменить виджеты» в macOS. Обычная подписанная версия виджета использует App Groups и подходящую подпись обеих целей. Локальная сборка вместо этого использует ограниченную очередь файлов; работу WidgetKit необходимо проверить на целевом Mac.
