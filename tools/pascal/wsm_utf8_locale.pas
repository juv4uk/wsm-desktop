unit wsm_utf8_locale;
{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }

{ Джерело проєкту - UTF-8, і внутрішній текст теж UTF-8. Але FPC перетворює
  рядкові літерали на AnsiString через системну кодову сторінку, а вона
  залежить від локалі ранера: під LC_ALL=C кирилиця транслітерується в
  латинку ("вміст" -> "vmist") і файли виходять іншими байтами.

  Цей unit фіксує кодову сторінку один раз на старті програми, щоб байти не
  залежали від LANG/LC_ALL. Підключати в uses кожній хост-програмі, яка
  пише або порівнює текст. }

{$mode fpc}{$modeswitch result}{$modeswitch out}{$modeswitch exceptions}{$H+}{$CODEPAGE UTF8}

interface

{ Повертає True, якщо кодова сторінка справді UTF-8. Потрібно для тестів:
  підміна локалі не мусить міняти результат. }
function Utf8LocaleIsPinned: Boolean;

implementation

uses
  SysUtils;

function Utf8LocaleIsPinned: Boolean;
begin
  Result := (DefaultSystemCodePage = CP_UTF8);
end;

initialization
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  SetTextCodePage(Output, CP_UTF8);
  SetTextCodePage(ErrOutput, CP_UTF8);
end.
