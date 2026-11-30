# Pupfish Mobile

Aplikacja Flutter dla społeczności graczy. Interfejs wykorzystuje turkusowe
akcenty, jasny motyw i ciemny wariant. Nawigacja: Start, Odkrywaj, Dyskusje,
Biblioteka i Profil.

## Wygląd

Przełącznik w nagłówku zmienia jasny/ciemny motyw. W profilu dostępne są
także przyciski „Jasny” i „Ciemny”. Wybór jest zapisywany w preferencjach
urządzenia i przywracany przy kolejnym uruchomieniu; zmiana zachowuje nawigację,
formularze i dane otwartych ekranów.

Kolory pochodzą z `AppPalette` (rozszerzenia motywu Fluttera), dzięki czemu
ekrany, formularze, karty i okna modalne przełączają się razem.

## Dostępne funkcje

- Logowanie, rejestracja i wylogowanie przez istniejące API.
- Biblioteka z okładkami, widokiem siatki/listy, wyszukiwaniem, filtrami
  i sortowaniem wczytanych gier.
- Edycja statusu i własnej oceny 1–10, w tym usuwanie oceny.
- Katalog, ranking społeczności, szczegóły gier i aktualności Steam.
- Nagłówki, pasek aplikacji i wyszukiwarki przewijają się razem z zawartością.
  Katalog i dyskusje mają jeden obszar przewijania, wraz z paginacją.
- Sekcja „Dla Ciebie” z rekomendacjami oraz uzasadnieniem wyboru gier.
  Propozycje odświeżają się po powrocie na Start i po przeciągnięciu ekranu.
  Serwer odczytuje gotową listę z bazy i przelicza ją po zmianach w tle
  w tej samej usłudze API, również na Render Free.
  Aplikacja automatycznie sprawdza zakończenie przygotowania i zachowuje
  poprzednie propozycje podczas odświeżania. Przewijanie nie pobiera ich ponownie.
  Przy braku danych można przejść do biblioteki, aby ocenić pierwsze gry.
- Osobne oceny „Krytycy IGDB” i „Gracze Pupfish”, w skali do 10,
  wraz z liczbą głosów. Brak ocen jest pokazany wprost. Ranking „Najlepsze”
  korzysta wyłącznie ze średniej ocen graczy Pupfisha; przy remisie decyduje
  liczba głosów. W rankingu najpierw widoczna jest ocena graczy.
- Posty, komentarze oraz zarządzanie platformami.
- Profile graczy otwierane z nazw autorów postów i komentarzy, z publiczną
  biblioteką, statusami i ocenami oraz wczytywaniem kolejnych stron.
- Znajomi: wyszukiwanie po nazwie, wysyłanie, akceptowanie, odrzucanie
  i anulowanie zaproszeń oraz usuwanie znajomości.
- Zmiana własnej unikalnej nazwy w profilu. Przy rejestracji pusta nazwa
  powoduje nadanie losowej nazwy przez serwer; ekran pokazuje ją i przenosi
  do formularza logowania. Zmiana nazwy zmienia też nazwę do logowania.

Biblioteka zachowuje paginację. Podsumowanie, wyszukiwanie, filtry i sortowanie
obejmują wczytane wpisy; przy kolejnych stronach ekran wyraźnie pokazuje ten zakres.

## Placeholdery

Powiadomienia, reset hasła, prywatne notatki i usuwanie gier zachowują
oznaczenie „Wkrótce”. Logowanie, katalog i biblioteka korzystają z API.

## Uruchamianie i weryfikacja

Konfiguracja adresu API znajduje się w `lib/config/api_config.dart`.

```sh
flutter pub get
flutter run
flutter analyze --no-pub
flutter test --no-pub
```

Testy obejmują nawigację, paginację, filtrowanie, udany i nieudany zapis
oceny oraz trwałość ustawień i zmianę motywu na otwartych ekranach i w oknach.
Testy układu sprawdzają także ekran o szerokości 320 px.
Profile i znajomi mają testy nawigacji, zaproszeń, zmiany nazwy, paginacji
biblioteki, odświeżania tokenu oraz komunikatów walidacji API.

Opcjonalny eksport podglądów testowych:

```sh
flutter test test/library_design_test.dart --dart-define=UI_PREVIEW_DIR=build/ui-preview
```

Parametr `UI_FONT_DIR` może wskazywać katalog
`<flutter-sdk>/bin/cache/artifacts/material_fonts`, aby podglądy używały
fontów Roboto i ikon Material zamiast standardowego fontu testowego Fluttera.
