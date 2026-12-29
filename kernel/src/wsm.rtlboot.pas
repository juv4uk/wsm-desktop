{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Підготовка RTL до запуску інших модулів: купа ядра й ~диспетчер потоків~.

  Купа: власний wsm.kheap. Статична арена у .bss; брати пам'ять з карти
  BootInfo — окремий крок (#1325).

  Потоки: ядро однопотокове, а Classes і SysUtils (їх тягнуть vy_settings, vy_net,
  vy_realfs) під час запуску створюють замки й події; без диспетчера RTL зупиняє
  ядро. Ставимо порожні замки й події, що нікого не чекають. Коли з~являться
  переривання, що чіпають спільні об~єкти, замки стануть справжніми.

  Модуль має стояти в program першим: його initialization виконується одразу після
  system і раніше за всіх, кому потрібні память чи замки.
}
unit wsm.rtlboot;

{$mode fpc}{$J-}{$CODEPAGE UTF8}
{$asmmode intel}

interface

implementation

{ heapmgr тут лише для порядку, прибирати не можна: його тягне sysutils, і він
  ставить свій диспетчер пам'яті у своїй initialization. Названий тут, він
  виконується раніше, а наш - після. Без цього його порожня купа замінює нашу,
  і ядро зупиняється при запуску з кодом 203. }
uses
  {$IFDEF EMBEDDED}heapmgr,{$ENDIF}   { у хостових самотестах такого юніта нема }
  wsm.kheap;

const
  HeapBytes = 16 * 1024 * 1024;

var
  Heap: array[0..HeapBytes - 1] of Byte;

{ TMemoryManager вимагає нетипізований var ABI. Кісточка приймає його
  лише в assembler routine; логіка замків тут навмисно порожня до SMP. }
procedure NoLock(var CS); assembler; nostackframe;
asm
  ret
end;

function AlwaysLocked(var CS): LongInt; assembler; nostackframe;
asm
  mov eax, 1
  ret
end;

function NoBasicEvent(EventAttributes: Pointer; AManualReset, InitialState: Boolean;
  const Name: AnsiString): PEventState; assembler; nostackframe;
asm
  mov rax, 1
  ret
end;

procedure NoBasicAction(State: PEventState);
begin
end;

function NoBasicWait(Timeout: Cardinal; State: PEventState; FUseComWait: Boolean): LongInt;
begin
  NoBasicWait := 0;
end;

function NoEvent: PRTLEvent;
begin
  NoEvent := PRTLEvent(PtrUInt(1));
end;

procedure NoEventAction(AEvent: PRTLEvent);
begin
end;

function NoEventWait(AEvent: PRTLEvent; Timeout: LongInt): Boolean;
begin
  NoEventWait := True;
end;

{ Перетворення рядків. У вільному RTL їх нема (порожні вказівники), а SysUtils кличе їх,
  щойно шлях чи текст міняє кодування. У ядрі однобайтовий рядок це завжди UTF-8. }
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

{ Решта операцій з текстом. Порожній вказівник тут означає падіння ядра на першому
  ж Format чи порівнянні рядків, тож заповнюємо всі. Регістр і порівняння -
  побайтові (латиниця), цього досить для службових ключів і форматів. }
function AsciiUpperAnsi(const S: AnsiString): AnsiString;
var
  I: SizeInt;
begin
  AsciiUpperAnsi := S;
  for I := 1 to Length(AsciiUpperAnsi) do
    if AsciiUpperAnsi[I] in ['a'..'z'] then
      AsciiUpperAnsi[I] := AnsiChar(Ord(AsciiUpperAnsi[I]) - 32);
end;

function AsciiLowerAnsi(const S: AnsiString): AnsiString;
var
  I: SizeInt;
begin
  AsciiLowerAnsi := S;
  for I := 1 to Length(AsciiLowerAnsi) do
    if AsciiLowerAnsi[I] in ['A'..'Z'] then
      AsciiLowerAnsi[I] := AnsiChar(Ord(AsciiLowerAnsi[I]) + 32);
end;

function AsciiUpperUnicode(const S: UnicodeString): UnicodeString;
var
  I: SizeInt;
begin
  AsciiUpperUnicode := S;
  for I := 1 to Length(AsciiUpperUnicode) do
    if (AsciiUpperUnicode[I] >= 'a') and (AsciiUpperUnicode[I] <= 'z') then
      AsciiUpperUnicode[I] := UnicodeChar(Ord(AsciiUpperUnicode[I]) - 32);
end;

function AsciiLowerUnicode(const S: UnicodeString): UnicodeString;
var
  I: SizeInt;
begin
  AsciiLowerUnicode := S;
  for I := 1 to Length(AsciiLowerUnicode) do
    if (AsciiLowerUnicode[I] >= 'A') and (AsciiLowerUnicode[I] <= 'Z') then
      AsciiLowerUnicode[I] := UnicodeChar(Ord(AsciiLowerUnicode[I]) + 32);
end;

{ Порівняння перших Max байтів двох рядків з нулем у кінці. }
function CompareChars(A, B: PAnsiChar; Max: PtrUInt; IgnoreCase: Boolean): PtrInt;
var
  X, Y: Byte;
begin
  CompareChars := 0;
  while Max > 0 do
  begin
    X := Ord(A^);
    Y := Ord(B^);
    if IgnoreCase then
    begin
      if (X >= 97) and (X <= 122) then Dec(X, 32);
      if (Y >= 97) and (Y <= 122) then Dec(Y, 32);
    end;
    if (X <> Y) or (X = 0) then
      Exit(PtrInt(X) - PtrInt(Y));
    Inc(A);
    Inc(B);
    Dec(Max);
  end;
end;

function StrCompBytes(S1, S2: PAnsiChar): PtrInt;
begin
  StrCompBytes := CompareChars(S1, S2, High(PtrUInt), False);
end;

function StrICompBytes(S1, S2: PAnsiChar): PtrInt;
begin
  StrICompBytes := CompareChars(S1, S2, High(PtrUInt), True);
end;

function StrLCompBytes(S1, S2: PAnsiChar; MaxLen: PtrUInt): PtrInt;
begin
  StrLCompBytes := CompareChars(S1, S2, MaxLen, False);
end;

function StrLICompBytes(S1, S2: PAnsiChar; MaxLen: PtrUInt): PtrInt;
begin
  StrLICompBytes := CompareChars(S1, S2, MaxLen, True);
end;

{ Рядки з довжиною можуть містити нулі, тому порівнюються за довжиною. }
function CompareLen(const A, B: AnsiString; IgnoreCase: Boolean): PtrInt;
var
  I, N: SizeInt;
  X, Y: AnsiString;
begin
  X := A;
  Y := B;
  if IgnoreCase then
  begin
    X := AsciiUpperAnsi(A);
    Y := AsciiUpperAnsi(B);
  end;
  N := Length(X);
  if Length(Y) < N then
    N := Length(Y);
  for I := 1 to N do
    if X[I] <> Y[I] then
      Exit(Ord(X[I]) - Ord(Y[I]));
  CompareLen := Length(X) - Length(Y);
end;

function CompareStrBytes(const S1, S2: AnsiString): PtrInt;
begin
  CompareStrBytes := CompareLen(S1, S2, False);
end;

function CompareTextBytes(const S1, S2: AnsiString): PtrInt;
begin
  CompareTextBytes := CompareLen(S1, S2, True);
end;

function StrLowerBytes(Str: PAnsiChar): PAnsiChar;
var
  P: PAnsiChar;
begin
  P := Str;
  while P^ <> #0 do
  begin
    if P^ in ['A'..'Z'] then
      P^ := AnsiChar(Ord(P^) + 32);
    Inc(P);
  end;
  StrLowerBytes := Str;
end;

function StrUpperBytes(Str: PAnsiChar): PAnsiChar;
var
  P: PAnsiChar;
begin
  P := Str;
  while P^ <> #0 do
  begin
    if P^ in ['a'..'z'] then
      P^ := AnsiChar(Ord(P^) - 32);
    Inc(P);
  end;
  StrUpperBytes := Str;
end;

{ Довжина одного символу UTF-8; -1 для обірваного чи хибного. }
function Utf8PointLength(const Str: PAnsiChar; MaxLookAead: PtrInt): PtrInt;
var
  B: Byte;
  I, N: PtrInt;
begin
  if MaxLookAead <= 0 then
    Exit(-1);
  B := Ord(Str^);
  if B = 0 then
    Exit(0);
  if B < $80 then
    Exit(1);
  if (B and $E0) = $C0 then N := 2
  else if (B and $F0) = $E0 then N := 3
  else if (B and $F8) = $F0 then N := 4
  else Exit(-1);
  if N > MaxLookAead then
    Exit(-1);
  for I := 1 to N - 1 do
    if (Ord(Str[I]) and $C0) <> $80 then
      Exit(-1);
  Utf8PointLength := N;
end;

function Utf8CharCount(const Str: PAnsiChar): PtrInt;
var
  P: PAnsiChar;
  N: PtrInt;
begin
  Utf8CharCount := 0;
  P := Str;
  while P^ <> #0 do
  begin
    N := Utf8PointLength(P, 4);
    if N < 1 then
      N := 1;
    Inc(P, N);
    Inc(Utf8CharCount);
  end;
end;

function Utf8CodePage(const StdCp: TStandardCodePageEnum): TSystemCodePage;
begin
  Utf8CodePage := CP_UTF8;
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
  Strings.Wide2AnsiMoveProc := @KernelUnicodeToAnsi;
  Strings.Ansi2WideMoveProc := @KernelAnsiToUnicode;
  Strings.UpperAnsiStringProc := @AsciiUpperAnsi;
  Strings.LowerAnsiStringProc := @AsciiLowerAnsi;
  Strings.UpperUnicodeStringProc := @AsciiUpperUnicode;
  Strings.LowerUnicodeStringProc := @AsciiLowerUnicode;
  { x86_64-embedded: FPC aliases WideString to UnicodeString here. }
  Strings.UpperWideStringProc := Strings.UpperUnicodeStringProc;
  Strings.LowerWideStringProc := Strings.LowerUnicodeStringProc;
  Strings.CompareStrAnsiStringProc := @CompareStrBytes;
  Strings.CompareTextAnsiStringProc := @CompareTextBytes;
  Strings.StrCompAnsiStringProc := @StrCompBytes;
  Strings.StrICompAnsiStringProc := @StrICompBytes;
  Strings.StrLCompAnsiStringProc := @StrLCompBytes;
  Strings.StrLICompAnsiStringProc := @StrLICompBytes;
  Strings.StrLowerAnsiStringProc := @StrLowerBytes;
  Strings.StrUpperAnsiStringProc := @StrUpperBytes;
  Strings.CharLengthPCharProc := @Utf8CharCount;
  Strings.CodePointLengthProc := @Utf8PointLength;
  Strings.GetStandardCodePageProc := @Utf8CodePage;
  SetUnicodeStringManager(Strings);
end.
