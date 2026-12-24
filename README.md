# Fruitgram iOS

Облачная сборка Fruitgram для iPhone через GitHub Actions. Mac не нужен.

## Как получить приложение

1. Actions → «Fruitgram iOS» → Run workflow. С нуля сборка идёт около двух часов, повторная — 15–25 минут.
2. Скачать `Fruitgram-ipa` из раздела Artifacts.
3. Добавить свой ключ API на своём компьютере:

   ```
   python tools/add_key.py Fruitgram-cloud.ipa Fruitgram.ipa ios-key.txt
   ```

   В `ios-key.txt` одна строка: `<api id>:<api hash>`. Репозиторий публичный, поэтому ключа в облаке нет
   и добавлять его туда нельзя. Без ключа приложение запускается, но войти в аккаунт не получится.

## Куда можно установить

AltStore, SideStore, Sideloadly, LiveContainer и любая другая подпись. В сборке нет ничего, на что Apple
даёт права только за деньги (iCloud, Siri, расширения), поэтому она запускается и с бесплатным Apple ID.

LiveContainer на iOS 27 нужен из ночной сборки (nightly): версия 3.8.0 на новых iOS закрывает любое приложение.

## Если приложение закрылось при запуске

Откройте его ещё раз: Fruitgram покажет причину и кнопку «Скопировать отчёт». Этот же текст лежит в файле
`Documents/Fruitgram-crash.txt` (приложение «Файлы»).

## Проверки

* «Test in simulator» — запускает готовую сборку в симуляторе iPhone без прав Apple.
* «Test in LiveContainer» — то же самое внутри настоящего LiveContainer.
