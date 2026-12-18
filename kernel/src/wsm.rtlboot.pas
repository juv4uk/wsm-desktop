{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Підготовка RTL до запуску інших модулів: купа ядра й «диспетчер потоків».

  Купа: wsm.kheap замість heapmgr. Поки що статичний блок у .bss; брати память з
  карти BootInfo це окремий крок (#1325).

  Потоки: ядро однопотокове, а Classes і SysUtils (їх тягнуть vy_settings, vy_net,
  vy_realfs) під час запуску створюють замки й події; без диспетчера RTL зупиняє
  ядро. Ставимо порожні замки й події, що нікого не чекають. Коли зʼявляться
  переривання, що чіпають спільні обʼєкти, замки стануть справжніми.

  Модуль має стояти в program першим: його initialization виконується одразу після
  system і раніше за всіх, кому потрібні память чи замки.
}
unit wsm.rtlboot;

{$mode objfpc}{$J-}

interface

function WsmRtlBootKoi8USelfTest: Boolean;

implementation

{ heapmgr тут лише для порядку: його тягне sysutils, і він ставить свій диспетчер
  памяті у своїй initialization. Названий тут, він виконується раніше, а наш після. }
uses
  heapmgr,
  wsm.kheap,
  charset,
  cpkoi8_u;

const
  HeapBytes = 16 * 1024 * 1024;

type
  { Explicitly tagged KOI8-U string. The encoding table and conversions are
    supplied by the standard FPC charset mapping registered by cpkoi8_u. }
  TKoi8UString = type AnsiString(21866);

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

{ FPC's embedded RTL builds charset + cpall but omits the generic
  widestring manager from its default target unit list. Use the same public
  charset primitives directly; the actual mapping remains cpkoi8_u. }
procedure KernelUnicodeToAnsi(Source: PUnicodeChar;
  var Dest: RawByteString; CodePage: TSystemCodePage; Len: SizeInt);
var
  Mapping: punicodemap;
  Current: PUnicodeChar;
  EncodedByte: AnsiChar;
  EncodedLength: LongInt;
  I, ActualLength: SizeInt;
  CodePoint: TUnicodeChar;
  Size: SizeUInt;
begin
  SetLength(Dest, 0);
  if Len <= 0 then
  begin
    SetCodePage(Dest, CodePage, False);
    Exit;
  end;

  if (CodePage = CP_UTF8) or (CodePage = CP_NONE) then
  begin
    SetLength(Dest, Len * 3);
    Size := UnicodeToUtf8(PAnsiChar(Pointer(Dest)), Length(Dest) + 1,
      Source, Len);
    if Size > 0 then
      SetLength(Dest, Size - 1)
    else
      SetLength(Dest, 0);
    SetCodePage(Dest, CodePage, False);
    Exit;
  end;

  if CodePage <> 21866 then
  begin
    SetCodePage(Dest, CodePage, False);
    Exit;
  end;

  Mapping := GetMap(CodePage);
  if Mapping = nil then
    Exit;

  { KOI8-U is single-byte: every representable Unicode scalar maps to
    exactly one byte. Verify the reverse lookup before accepting it. }
  SetLength(Dest, Len);
  ActualLength := 0;
  Current := Source;
  for I := 1 to Len do
  begin
    CodePoint := TUnicodeChar(Current^);
    EncodedLength := GetAscii(CodePoint, Mapping,
      PAnsiChar(@EncodedByte), SizeOf(EncodedByte));
    if (EncodedLength <> 1) or
       (GetUnicode(EncodedByte, Mapping) <> CodePoint) then
    begin
      SetLength(Dest, 0);
      SetCodePage(Dest, CodePage, False);
      Exit;
    end;
    Inc(ActualLength);
    Dest[ActualLength] := EncodedByte;
    Inc(Current);
  end;
  SetLength(Dest, ActualLength);
  SetCodePage(Dest, CodePage, False);
end;

procedure KernelAnsiToUnicode(Source: PAnsiChar;
  CodePage: TSystemCodePage; var Dest: UnicodeString; Len: SizeInt);
var
  Mapping: punicodemap;
  DestLength: LongInt;
  Size: SizeUInt;
begin
  SetLength(Dest, 0);
  if Len <= 0 then
    Exit;

  if (CodePage = CP_UTF8) or (CodePage = CP_NONE) then
  begin
    SetLength(Dest, Len);
    Size := Utf8ToUnicode(PUnicodeChar(Pointer(Dest)), Length(Dest) + 1,
      Source, Len);
    if Size > 0 then
      SetLength(Dest, Size - 1)
    else
      SetLength(Dest, 0);
    Exit;
  end;

  if CodePage <> 21866 then
    Exit;

  Mapping := GetMap(CodePage);
  if Mapping = nil then
    Exit;

  DestLength := GetUnicode(Source, Len, Mapping, nil);
  if DestLength < 0 then
    Exit;
  SetLength(Dest, DestLength);
  if DestLength > 0 then
    GetUnicode(Source, Len, Mapping,
      tunicodestring(Pointer(Dest)));
end;

function WsmRtlBootKoi8USelfTest: Boolean;
var
  Source, RoundTrip: TKoi8UString;
  Decoded, Unsupported: UnicodeString;
  Rejected: TKoi8UString;
  LegacyUtf8, LegacyAgain: UTF8String;
  LegacyDecoded: UnicodeString;
  I: SizeInt;
  Mapping: punicodemap;
begin
  Result := False;

  { cpkoi8_u registers the official table in the standard charset manager. }
  Mapping := GetMap(21866);
  if (Mapping = nil) or (Mapping^.lastchar <> 255) or
     (Mapping^.reversemaplength <> 256) or
     (Mapping^.cp <> 21866) or (Mapping^.cpname <> 'koi8-u') then
    Exit;

  { Exercise every byte, including NUL, all Ukrainian letters, graphics,
    mathematical characters and the final byte $FF. }
  SetLength(Source, 256);
  for I := 0 to 255 do
    Source[I + 1] := AnsiChar(I);

  if StringCodePage(Source) <> 21866 then
    Exit;

  Decoded := UnicodeString(Source);
  if Length(Decoded) <> 256 then
    Exit;

  { RFC 2319 anchors, including the verified B4 -> U+0404 erratum. }
  if Ord(Decoded[$80 + 1]) <> $2500 then Exit;
  if Ord(Decoded[$96 + 1]) <> $221A then Exit;
  if Ord(Decoded[$A4 + 1]) <> $0454 then Exit;
  if Ord(Decoded[$A6 + 1]) <> $0456 then Exit;
  if Ord(Decoded[$A7 + 1]) <> $0457 then Exit;
  if Ord(Decoded[$AD + 1]) <> $0491 then Exit;
  if Ord(Decoded[$B4 + 1]) <> $0404 then Exit;
  if Ord(Decoded[$B6 + 1]) <> $0406 then Exit;
  if Ord(Decoded[$B7 + 1]) <> $0407 then Exit;
  if Ord(Decoded[$BD + 1]) <> $0490 then Exit;

  RoundTrip := TKoi8UString(Decoded);
  if StringCodePage(RoundTrip) <> 21866 then
    Exit;
  if Length(RoundTrip) <> 256 then
    Exit;

  for I := 0 to 255 do
    if Ord(RoundTrip[I + 1]) <> I then
      Exit;

  { A non-KOI8-U scalar must not be replaced silently with '?'. }
  SetLength(Unsupported, 1);
  Unsupported[1] := WideChar($2603);
  Rejected := TKoi8UString(Unsupported);
  if Length(Rejected) <> 0 then
    Exit;

  { The UI is still in its explicit UTF-8 transition path. Verify that the
    prior CP_UTF8 adapter remains byte-exact while KOI8-U is added. }
  LegacyUtf8 := Chr($D0) + Chr($9F) + Chr($D1) + Chr($80);
  LegacyDecoded := UnicodeString(LegacyUtf8);
  if (Length(LegacyDecoded) <> 2) or
     (Ord(LegacyDecoded[1]) <> $041F) or
     (Ord(LegacyDecoded[2]) <> $0440) then
    Exit;
  LegacyAgain := UTF8String(LegacyDecoded);
  if LegacyAgain <> LegacyUtf8 then
    Exit;

  Result := True;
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
