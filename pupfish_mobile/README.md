# Pupfish Mobile

Aplikacja Flutter dla społeczności graczy. Interfejs wykorzystuje ciemny motyw,
fioletowe akcenty i układ biblioteki z przesłanego projektu.

## Dostępne funkcje

- Logowanie, rejestracja i wylogowanie przez istniejące API.
- Biblioteka z okładkami, widokiem siatki/listy, wyszukiwaniem, filtrami
  i sortowaniem wczytanych gier.
- Edycja statusu i własnej oceny 1–10, w tym usuwanie oceny.
- Katalog, ranking społeczności, szczegóły gier i aktualności Steam.
- Posty, komentarze oraz zarządzanie platformami.

Biblioteka zachowuje paginację. Podsumowanie, wyszukiwanie, filtry i sortowanie
obejmują wczytane wpisy; przy kolejnych stronach ekran wyraźnie pokazuje ten zakres.

## Placeholdery

Oznaczenie „Wkrótce” obejmuje znajomych i zaproszenia, personalizowane
rekomendacje, pełne statystyki, edycję profilu, ulubione gry, prywatność,
powiadomienia, reset hasła, prywatne notatki, usuwanie gier oraz dodatkowe
statusy „Posiadane” i „Lista życzeń”. Te elementy nie zapisują zmian
i nie prezentują fikcyjnych danych konta.

## Uruchamianie i weryfikacja

Konfiguracja adresu API znajduje się w `lib/config/api_config.dart`.

```sh
flutter pub get
flutter run
flutter analyze --no-pub
flutter test --no-pub
```

Testy obejmują nawigację, paginację, filtrowanie oraz udany i nieudany zapis
oceny. Testy układu sprawdzają także ekran o szerokości 320 px.

Opcjonalny eksport podglądów testowych:

```sh
flutter test test/library_design_test.dart --dart-define=UI_PREVIEW_DIR=build/ui-preview
```

Parametr `UI_FONT_DIR` może wskazywać katalog
`<flutter-sdk>/bin/cache/artifacts/material_fonts`, aby podglądy używały
fontów Roboto i ikon Material zamiast standardowego fontu testowego Fluttera.
