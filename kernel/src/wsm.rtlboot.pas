{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  П╕дготовка RTL до запуску ╕нших модул╕в: купа ядра й ~диспетчер поток╕в~.

  Купа: wsm.kheap зам╕сть heapmgr. Поки що статичний блок у .bss; брати память з
  карти BootInfo це окремий крок (#1325).

  Потоки: ядро однопотокове, а Classes ╕ SysUtils (╖х тягнуть vy_settings, vy_net,
  vy_realfs) п╕д час запуску створюють замки й под╕╖; без диспетчера RTL зупиня╓
  ядро. Ставимо порожн╕ замки й под╕╖, що н╕кого не чекають. Коли з~являться
  переривання, що ч╕пають сп╕льн╕ об~╓кти, замки стануть справжн╕ми.

  Модуль ма╓ стояти в program першим: його initialization викону╓ться одразу п╕сля
  system ╕ ран╕ше за вс╕х, кому потр╕бн╕ память чи замки.
}
unit wsm.rtlboot;

{$mode objfpc}{$J-}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

interface

implementation

{ heapmgr тут лише для порядку: його тягне sysutils, ╕ в╕н ставить св╕й диспетчер
  памят╕ у сво╖й initialization. Названий тут, в╕н викону╓ться ран╕ше, а наш п╕сля. }
uses
  heapmgr,
  wsm.kheap;

const
  HeapBytes = 16 * 1024 * 1024;

var
  Heap: array[0..HeapBytes - 1] of Byte;

procedure NoLock(var CS);
begin
end;

function AlwaysLocked(var CS): LongInt;
begin
  Result := 1;
end;

function NoBasicEvent(EventAttributes: Pointer; AManualReset, InitialState: Boolean;
  const Name: AnsiString): PEventState;
begin
  Result := PEventState(PtrUInt(1));
end;

procedure NoBasicAction(State: PEventState);
begin
end;

function NoBasicWait(Timeout: Cardinal; State: PEventState; FUseComWait: Boolean): LongInt;
begin
  Result := 0;
end;

function NoEvent: PRTLEvent;
begin
  Result := PRTLEvent(PtrUInt(1));
end;

procedure NoEventAction(AEvent: PRTLEvent);
begin
end;

function NoEventWait(AEvent: PRTLEvent; Timeout: LongInt): Boolean;
begin
  Result := True;
end;

{ Перетворення рядк╕в. У в╕льному RTL ╖х нема (порожн╕ вказ╕вники), а SysUtils кличе ╖х,
  щойно шлях чи текст м╕ня╓ кодування. У ядр╕ однобайтовий рядок це завжди UTF-8. }
procedure KernelUnicodeToAnsi(Source: PUnicodeChar; var Dest: RawByteString;
  CodePage: TSystemCodePage; Len: SizeInt);
var
  Size: SizeUInt;
begin
  SetLength(Dest, Len * 3);
  if Len <= 0 then
    Exit;
  Size := UnicodeToUtf8(PAnsiChar(Pointer(Dest)), Length(Dest) + 1, Source, Len);
  if Size > 0 then
    SetLength(Dest, Size - 1)
  else
    SetLength(Dest, 0);
  SetCodePage(Dest, CodePage, False);
end;

procedure KernelAnsiToUnicode(Source: PAnsiChar; CodePage: TSystemCodePage;
  var Dest: UnicodeString; Len: SizeInt);
var
  Size: SizeUInt;
begin
  SetLength(Dest, Len);
  if Len <= 0 then
    Exit;
  Size := Utf8ToUnicode(PUnicodeChar(Pointer(Dest)), Length(Dest) + 1, Source, Len);
  if Size > 0 then
    SetLength(Dest, Size - 1)
  else
    SetLength(Dest, 0);
end;

var
  Manager: TThreadManager;
  Strings: TUnicodeStringManager;

initialization
  KHeapInit(@Heap, HeapBytes);
  KHeapInstall;
  GetThreadManager(Manager);
  Manager.InitCriticalSection := @NoLock;
  Manager.DoneCriticalSection := @NoLock;
  Manager.EnterCriticalSection := @NoLock;
  Manager.TryEnterCriticalSection := @AlwaysLocked;
  Manager.LeaveCriticalSection := @NoLock;
  Manager.BasicEventCreate := @NoBasicEvent;
  Manager.BasicEventDestroy := @NoBasicAction;
  Manager.BasicEventResetEvent := @NoBasicAction;
  Manager.BasicEventSetEvent := @NoBasicAction;
  Manager.BasiceventWaitFOr := @NoBasicWait;
  Manager.RTLEventCreate := @NoEvent;
  Manager.RTLEventDestroy := @NoEventAction;
  Manager.RTLEventSetEvent := @NoEventAction;
  Manager.RTLEventResetEvent := @NoEventAction;
  Manager.RTLEventWaitFor := @NoEventAction;
  Manager.RTLEventWaitForTimeout := @NoEventWait;
  SetThreadManager(Manager);
  GetUnicodeStringManager(Strings);
  Strings.Unicode2AnsiMoveProc := @KernelUnicodeToAnsi;
  Strings.Ansi2UnicodeMoveProc := @KernelAnsiToUnicode;
  SetUnicodeStringManager(Strings);
end.
