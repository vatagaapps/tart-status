<p align="center">
  <img src="Resources/AppIcon-preview.png" width="132" alt="Значок приложения TartStatus">
</p>

<h1 align="center">TartStatus</h1>

<p align="center">
  Виртуальные машины Tart в одном клике.<br>
  Бесплатная легковесная нативная оболочка для строки меню и виджетов macOS.
</p>

<p align="center">
  <a href="#установка">Установка</a> ·
  <a href="#возможности">Возможности</a> ·
  <a href="docs/guide.ru.md">Руководство</a> ·
  <a href="docs/roadmap.ru.md">Дорожная карта</a> ·
  <a href="https://github.com/vatagaapps/tart-status/releases">Релизы</a> ·
  <a href="README.md">English</a>
</p>

<p align="center">
  <a href="https://github.com/vatagaapps/tart-status/releases"><img src="https://img.shields.io/github/v/release/vatagaapps/tart-status?include_prereleases&amp;label=source%20release&amp;color=16836b" alt="Последний релиз исходников"></a>
  <a href="https://github.com/vatagaapps/tart-status/actions/workflows/ci.yml"><img src="https://github.com/vatagaapps/tart-status/actions/workflows/ci.yml/badge.svg?branch=main" alt="Статус CI"></a>
  <a href="#установка"><img src="https://img.shields.io/badge/macOS-14%2B%20%7C%20Apple%20Silicon-30363d" alt="macOS 14 и новее, Apple Silicon"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue" alt="Лицензия MIT"></a>
</p>

<p align="center">
  <a href="docs/media/vm-settings.png"><img src="docs/media/vm-settings.png" width="48%" alt="Настройки виртуальной машины"></a>
  <a href="docs/media/create-vm.png"><img src="docs/media/create-vm.png" width="48%" alt="Создание виртуальной машины"></a>
</p>
<p align="center">
  <a href="docs/media/widget-preview.png"><img src="docs/media/widget-preview.png" width="360" alt="Виджет TartStatus"></a>
</p>
<p align="center"><sub>Интерфейс TartStatus с тестовыми данными ВМ.</sub></p>

Управляйте виртуальными машинами [Tart](https://tart.run/) без переключения в терминал для повседневных операций. Проверяйте состояние ВМ, запускайте и останавливайте их, настраивайте ресурсы и подключайтесь к экрану. TartStatus использует существующие виртуальные машины и CLI Tart; отдельный гипервизор не входит в состав приложения.

<details>
<summary>Демонстрация интерфейса</summary>

![Демонстрация интерфейса TartStatus](docs/media/demo.gif)

</details>

## Возможности

### Управление из строки меню и с рабочего стола

- Мониторинг локальных ВМ, включая состояние и IP-адрес при его доступности.
- Запуск без окна или с графическим окном, штатное завершение и отдельное подтверждаемое аварийное завершение.
- Интерактивные виджеты малого, среднего и большого размера.
- Screen Sharing для запущенной ВМ с разрешённым доступом на стороне гостевой системы.

### Создание и настройка виртуальных машин

- Создание и клонирование ВМ из локальных машин, OCI-образов или IPSW при наличии поддержки в Tart.
- Настройка CPU, оперативной памяти, увеличения диска и общих папок с правами только на чтение или с явно разрешённой записью.
- Выбор NAT или сетевого моста для каждой ВМ. Просмотр расположения ВМ и выделенного места на диске.

### Управление жизненным циклом ВМ

- Режим сна ВМ и возобновление работы при совместимой конфигурации.
- Экспорт остановленных ВМ в локальный архив и импорт под новым именем при наличии поддержки в Tart.
- Необязательный запуск TartStatus при входе в систему без автоматического запуска ВМ.
- Локальные горячие клавиши для настроек, создания ВМ и обновления статуса.

## Установка

TartStatus доступен в виде **предварительного релиза исходного кода**. Подписанные и нотаризованные бинарные сборки пока не распространяются.

**Требования:** Mac на Apple Silicon, macOS 14 или новее, отдельно установленный Tart, совместимый полный Xcode (16+) и XcodeGen. Доступность отдельных функций зависит от версий Tart и macOS.

Для сборки используйте собственную Apple Developer Team с необходимой поддержкой App Groups:

```sh
git clone https://github.com/vatagaapps/tart-status.git
cd tart-status
brew install xcodegen
cp Developer.xcconfig.template Developer.xcconfig
```

Укажите собственный Team ID и уникальный префикс идентификаторов в `Developer.xcconfig`, затем сгенерируйте и откройте проект Xcode:

```sh
xcodegen generate
open TartStatus.xcodeproj
```

[Полная инструкция по сборке и подписи](docs/build.ru.md) описывает обе цели, включая локальную тестовую сборку ad hoc.

## Локальное управление

TartStatus управляет локальными ВМ через CLI Tart. Аналитика и внешнее отслеживание не используются. Общие папки по умолчанию доступны только для чтения; аварийное завершение требует подтверждения. ВМ не запускаются автоматически. Обновления WidgetKit планирует macOS.

Проверяйте новые сценарии на отдельной тестовой ВМ до работы с ценными данными. В [руководстве](docs/guide.ru.md) описаны сеть, совместимость режима сна, хранилище, резервные копии и работа виджетов.

## Документация

- [Сборка и подпись](docs/build.ru.md)
- [Руководство пользователя](docs/guide.ru.md)
- [Дорожная карта](docs/roadmap.ru.md)
- [Версионирование](docs/versioning.ru.md)
- [CI и автоматизированные проверки](https://github.com/vatagaapps/tart-status/actions)

## Участие в разработке

Приветствуются сообщения об ошибках и точечные улучшения. Указывайте версии macOS и Tart, шаги воспроизведения и вымышленные имена ВМ. Не публикуйте диски ВМ, учётные данные, личные IP-адреса и содержимое частных общих папок.

[Сообщить об ошибке](https://github.com/vatagaapps/tart-status/issues) · [Лицензия](LICENSE)

TartStatus распространяется по лицензии MIT и является независимым проектом. Tart — отдельная зависимость со своей [лицензией](https://github.com/openai/tart/blob/main/LICENSE).
