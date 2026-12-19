{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Джерело в KOI8-U, яке викону╓ться: доводить, що байти KOI8-U в код╕
  розп╕знаються й дають правильн╕ символи Unicode.

  Чому не AnsiString(21866): стоковий FPC не зна╓ KOI8-U н╕ за номером
  (2088, 21866, 878), н╕ за назвою (koi8u, KOI8U, koi8_u) - перев╕рено
  перебором. Попередня верс╕я цього файлу саме на цьому й була червоною.
  Тому беремо нашу власну перев╕рену таблицю: tools/pascal/koi8_u.pas.

  Л╕терали записан╕ #-посл╕довностями, щоб байти були р╕вно т╕, що
  написан╕, ╕ не залежали в╕д уявлень комп╕лятора про кодування джерела. }
program koi8u_source_runtime;
{$mode objfpc}{$H-}

uses SysUtils, koi8_u;

var
  Src: RawByteString;
  Utf8: RawByteString;
  Ok: Boolean;
begin
  { Прив╕т у KOI8-U: F0 D2 C9 D7 A6 D4 }
  Src := #$F0#$D2#$C9#$D7#$A6#$D4;
  if Length(Src) <> 6 then Halt(1);
  if Ord(Src[1]) <> $F0 then Halt(2);
  if Ord(Src[5]) <> $A6 then Halt(3);

  if Koi8uToCodepoint(Ord(Src[1])) <> $041F then Halt(4);
  if Koi8uToCodepoint(Ord(Src[5])) <> $0456 then Halt(5);

  { Укра╖нськ╕ л╕тери поза рос╕йською частиною таблиц╕:
    ╫=BD, ╜=AD, ╢=B4, ╤=B6, ╥=B7. }
  if Koi8uToCodepoint($BD) <> $0490 then Halt(6);
  if Koi8uToCodepoint($AD) <> $0491 then Halt(7);
  if Koi8uToCodepoint($B4) <> $0404 then Halt(8);
  if Koi8uToCodepoint($B6) <> $0406 then Halt(9);
  if Koi8uToCodepoint($B7) <> $0407 then Halt(10);

  { Повний круг: KOI8-U -> UTF-8 -> KOI8-U да╓ т╕ сам╕ байти. }
  Utf8 := Koi8uToUtf8(Src, Ok);
  if not Ok then Halt(11);
  if Utf8 <> #$D0#$9F#$D1#$80#$D0#$B8#$D0#$B2#$D1#$96#$D1#$82 then Halt(12);
  if Utf8ToKoi8u(Utf8, Ok) <> Src then Halt(13);
  if not Ok then Halt(14);

  WriteLn('KOI8U_SOURCE_RUNTIME_PASS');
end.
