{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ `PEventState` і `PRTLEvent` - вбудовані типи System FPC.

  Стіна збірки ядра: `kernel/src/wsm.rtlboot.pas:53` -

      function NoBasicEvent(...): PEventState; assembler; nostackframe;
      function NoEvent: PRTLEvent;

  Обидва - вказівники System на порожні непрозорі записи: `SizeOf(P) = 8`,
  `SizeOf(P^) = 0`, `P := nil` і `P = nil` працюють, імені самого запису
  (TEventState) у FPC немає. Кісточка їх не знала: `ResolveType` відмовляв
  `ceUnsupported` на `PEventState` у результаті функції, і `wsm.rtlboot.pas`
  стояв на рядку 53.

  Що перевіряється:

  - `PEventState` і `PRTLEvent` як тип змінної, параметра й результату;
  - `SizeOf(E)` = 8 і `SizeOf(E^)` = 0, як у FPC;
  - `nil`-присвоєння й порівняння з `nil`;
  - приведення `PRTLEvent(PtrUInt(1))`, як `NoEvent` у wsm.rtlboot.pas.

  Межа: це саме непрозорий вказівник. Полів у запису немає, тож
  `P^` не дає нічого, крім SizeOf і порівняння адрес.

  Порівнюється весь stdout побайтово й код виходу; FPC і Кісточка мусять дати
  те саме. }
{$mode fpc}{$CODEPAGE UTF8}{$H+}
program kernel_system_event_pointer;

var
  E: PEventState;
  T: PRTLEvent;

function MakeEvent: PRTLEvent;
begin
  MakeEvent := PRTLEvent(PtrUInt(1));
end;

procedure TakeEvent(AEvent: PRTLEvent);
begin
  if AEvent = nil then
    WriteLn('none');
end;

begin
  WriteLn(SizeOf(E), ' ', SizeOf(T));
  WriteLn(SizeOf(E^), ' ', SizeOf(T^));
  E := nil;
  T := nil;
  WriteLn(E = nil, ' ', T = nil);
  T := MakeEvent;
  WriteLn(T = nil);
  WriteLn(PtrUInt(T));
  TakeEvent(nil);
  TakeEvent(T);
  Halt(0);
end.
