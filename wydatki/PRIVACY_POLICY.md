# Polityka prywatności – Planer wydatków

Ostatnia aktualizacja: 2026-12-11

Aplikacja **Planer wydatków** umożliwia prowadzenie domowego budżetu lokalnie na urządzeniu lub w trybie synchronizacji z domownikami po zalogowaniu przez konto Google.

## 1. Jakie dane przetwarzamy
- **Tryb lokalny (bez logowania):** wszystkie dane o wypłatach, wydatkach stałych, zakupach i listach zakupów są zapisywane wyłącznie lokalnie w pamięci urządzenia (`SharedPreferences`) i nie są nigdzie wysyłane.
- **Tryb synchronizacji (po zalogowaniu przez Google):**
  - **Dane konta Google (Firebase Authentication):** identyfikator użytkownika (`UID`), adres e-mail oraz nazwa wyświetlana (imię i nazwisko) – używane wyłącznie do uwierzytelniania, wyświetlania autora wydatku i zapraszania domowników.
  - **Dane budżetu domowego (Cloud Firestore):** wpisy przychodów, wydatków, list zakupów oraz powiadomienia w aplikacji przypisane do wybranego wspólnego kodu budżetu.

## 2. Uprawnienia urządzenia
- **Powiadomienia (`POST_NOTIFICATIONS`):** opcjonalne, służą wyłącznie do przypomnień o terminach opłacenia wydatków stałych oraz powiadomień o wydatkach dodanych przez domowników.

## 3. Udostępnianie danych
- Dane **nie są** sprzedawane ani udostępniane podmiotom trzecim w celach reklamowych lub analitycznych.
- Dane są przechowywane w infrastrukturze Google Firebase wyłącznie w celu działania synchronizacji i autoryzacji.

## 4. Usuwanie konta i danych
Użytkownik może w każdej chwili trwale usunąć swoje konto i powiązane dane w aplikacji:
**Ustawienia → Wspólny budżet domowy → Usuń konto i dane**.

Usunięcie konta powoduje skasowanie konta uwierzytelniania Firebase, profilu użytkownika, powiadomień oraz (jeśli w budżecie nie ma innych domowników) samego budżetu z bazy danych.

W sprawach związanych z prywatnością lub usunięciem danych można również skontaktować się pod adresem: **Lukiwolow@gmail.com**.
