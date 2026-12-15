{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  Самотест рушія WebAssembly (vy_wasm, ADR 0016/0032 K4). Модулі зібрано вручну в байтах,
  щоб тест не залежав від жодного компілятора. Запуск: vy_wasm_selftest --selftest
}
{$mode objfpc}{$H+}
program vy_wasm_selftest;

uses
  vy_wasm;

var
  Checks, Failures: LongInt;

procedure Check(const Name: string; Ok: Boolean);
begin
  Inc(Checks);
  if Ok then
    WriteLn('ok   ', Name)
  else
  begin
    Inc(Failures);
    WriteLn('FAIL ', Name);
  end;
end;

{ "00 61 73 6D" -> байти }
function Hx(const S: string): AnsiString;
var
  K, V, N: LongInt;
  C: Char;
begin
  Result := '';
  V := 0;
  N := 0;
  for K := 1 to Length(S) do
  begin
    C := S[K];
    case C of
      '0'..'9': V := V * 16 + Ord(C) - 48;
      'A'..'F': V := V * 16 + Ord(C) - 55;
      'a'..'f': V := V * 16 + Ord(C) - 87;
    else
      Continue;
    end;
    Inc(N);
    if N = 2 then
    begin
      Result := Result + Char(V);
      V := 0;
      N := 0;
    end;
  end;
end;

const
  Head = '00 61 73 6D 01 00 00 00 ';

var
  HostCalls: LongInt = 0;
  AllowEnv: Boolean = True;

function Resolver(Ctx: Pointer; const ModName, Name: string): LongInt;
begin
  Result := -1;
  if AllowEnv and (ModName = 'env') and (Name = 'add10') then
    Result := 7;
end;

function HostCall(Ctx: Pointer; Inst: Pointer; HostId: LongInt; Args: PLongWord;
  NArgs: LongInt; out Res: LongWord): TWasmTrap;
begin
  Inc(HostCalls);
  Res := 0;
  Result := wtNone;
  if (HostId = 7) and (NArgs = 1) then
    Res := Args^ + 10
  else
    Result := wtHost;
end;

function Load(const Hex: string; out M: TWasmModule): string;
begin
  Result := WasmLoad(Hx(Head + Hex), M);
end;

{ Створює екземпляр з усією простотою; повертає помилку або ''. }
var
  Inst: TWasmInst;

function Boot(const Hex: string; Fuel: Int64): string;
var
  M: TWasmModule;
begin
  Result := Load(Hex, M);
  if Result <> '' then
    Exit;
  Result := WasmInstantiate(M, Inst, @Resolver, @HostCall, nil, Fuel, 0);
end;

function Run1(const Name: string; A: LongWord; out R: LongWord): TWasmTrap;
var
  Has: Boolean;
begin
  Result := WasmInvoke(Inst, WasmFindExport(Inst.M, Name), [A], R, Has);
end;

function Run2(const Name: string; A, B: LongWord; out R: LongWord): TWasmTrap;
var
  Has: Boolean;
begin
  Result := WasmInvoke(Inst, WasmFindExport(Inst.M, Name), [A, B], R, Has);
end;

var
  M: TWasmModule;
  R: LongWord;
  Err: string;
  T: TWasmTrap;
  Has: Boolean;
  Back: AnsiString;

begin
  if (ParamCount < 1) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('vy_wasm_selftest --selftest');
    Halt(2);
  end;

  { add(a, b) }
  Err := Boot('01 07 01 60 02 7F 7F 01 7F 03 02 01 00 07 07 01 03 61 64 64 00 00 ' +
    '0A 09 01 07 00 20 00 20 01 6A 0B', 1000);
  Check('add: модуль завантажується й створюється', Err = '');
  T := Run2('add', 40, 2, R);
  Check('add: 40+2=42', (T = wtNone) and (R = 42));
  T := Run2('add', $FFFFFFFF, 1, R);
  Check('add: обгортання за 32 біти', (T = wtNone) and (R = 0));
  T := WasmInvoke(Inst, 99, [], R, Has);
  Check('виклик неіснуючої функції: wtIndex', T = wtIndex);
  T := WasmInvoke(Inst, WasmFindExport(Inst.M, 'add'), [1], R, Has);
  Check('виклик з хибною кількістю аргументів: wtIndex', T = wtIndex);

  { fib: рекурсія, if/else з результатом }
  Err := Boot('01 06 01 60 01 7F 01 7F 03 02 01 00 07 07 01 03 66 69 62 00 00 ' +
    '0A 1E 01 1C 00 20 00 41 02 48 04 7F 20 00 05 20 00 41 01 6B 10 00 ' +
    '20 00 41 02 6B 10 00 6A 0B 0B', 1000000);
  Check('fib: модуль створено', Err = '');
  T := Run1('fib', 10, R);
  Check('fib(10)=55', (T = wtNone) and (R = 55));
  T := Run1('fib', 1, R);
  Check('fib(1)=1', (T = wtNone) and (R = 1));

  { сума 1..n: block, loop, br_if, br, локальна змінна }
  Err := Boot('01 06 01 60 01 7F 01 7F 03 02 01 00 07 07 01 03 73 75 6D 00 00 ' +
    '0A 23 01 21 01 01 7F 02 40 03 40 20 00 45 0D 01 20 01 20 00 6A 21 01 ' +
    '20 00 41 01 6B 21 00 0C 00 0B 0B 20 01 0B', 1000000);
  Check('sum: модуль створено', Err = '');
  T := Run1('sum', 100, R);
  Check('sum(100)=5050', (T = wtNone) and (R = 5050));
  T := Run1('sum', 0, R);
  Check('sum(0)=0: вихід з циклу на першому колі', (T = wtNone) and (R = 0));

  { нескінченний цикл зупиняє паливо }
  Err := Boot('01 04 01 60 00 00 03 02 01 00 07 08 01 04 73 70 69 6E 00 00 ' +
    '0A 09 01 07 00 03 40 0C 00 0B 0B', 10000);
  Check('spin: модуль створено', Err = '');
  T := WasmInvoke(Inst, WasmFindExport(Inst.M, 'spin'), [], R, Has);
  Check('spin: паливо вичерпано, система далі жива', T = wtFuel);

  { unreachable й глибина }
  Err := Boot('01 04 01 60 00 00 03 02 01 00 07 05 01 01 75 00 00 0A 05 01 03 00 00 0B', 1000);
  T := WasmInvoke(Inst, WasmFindExport(Inst.M, 'u'), [], R, Has);
  Check('unreachable: trap', (Err = '') and (T = wtUnreachable));
  Err := Boot('01 04 01 60 00 00 03 02 01 00 07 05 01 01 72 00 00 0A 06 01 04 00 10 00 0B', 1000000);
  T := WasmInvoke(Inst, WasmFindExport(Inst.M, 'r'), [], R, Has);
  Check('рекурсія без кінця: wtDepth, а не крах', (Err = '') and (T = wtDepth));

  { ділення }
  Err := Boot('01 07 01 60 02 7F 7F 01 7F 03 02 01 00 07 05 01 01 64 00 00 ' +
    '0A 09 01 07 00 20 00 20 01 6D 0B', 1000);
  Check('div: модуль створено', Err = '');
  T := Run2('d', 7, 2, R);
  Check('div_s: 7/2=3', (T = wtNone) and (R = 3));
  T := Run2('d', $FFFFFFF9, 2, R);
  Check('div_s: -7/2=-3 (до нуля)', (T = wtNone) and (R = $FFFFFFFD));
  T := Run2('d', 1, 0, R);
  Check('div_s: ділення на нуль', T = wtDivZero);
  T := Run2('d', $80000000, $FFFFFFFF, R);
  Check('div_s: INT_MIN / -1 переповнення', T = wtOverflow);

  { пам'ять }
  Err := Boot('01 0B 02 60 01 7F 01 7F 60 02 7F 7F 00 03 03 02 00 01 05 03 01 00 01 ' +
    '07 0B 02 02 6C 64 00 00 02 73 74 00 01 ' +
    '0A 13 02 07 00 20 00 28 02 00 0B 09 00 20 00 20 01 36 02 00 0B ' +
    '0B 08 01 00 41 10 0B 02 48 69', 100000);
  Check('пам''ять: модуль із сегментом даних створено', Err = '');
  T := Run1('ld', 16, R);
  Check('сегмент даних «Hi» лежить за адресою 16', (T = wtNone) and (R = $6948));
  T := Run2('st', 8, $DEADBEEF, R);
  T := Run1('ld', 8, R);
  Check('store/load: DEADBEEF', (T = wtNone) and (R = $DEADBEEF));
  T := Run1('ld', 65532, R);
  Check('load на останніх 4 байтах сторінки дозволено', T = wtNone);
  T := Run1('ld', 65533, R);
  Check('load через кордон сторінки: wtMemory', T = wtMemory);
  T := Run1('ld', 65536, R);
  Check('load за межею пам''яті: wtMemory', T = wtMemory);
  T := Run1('ld', $FFFFFFFF, R);
  Check('load за адресою 2^32-1: wtMemory, без переповнення', T = wtMemory);
  Check('хост читає пам''ять модуля', WasmMemRead(Inst, 16, 2, Back) and (Back = 'Hi'));
  Check('хост не читає поза пам''яттю', not WasmMemRead(Inst, 65535, 2, Back));
  Check('хост пише в пам''ять модуля', WasmMemWrite(Inst, 20, 'ok'));
  Check('хост не пише поза пам''яттю', not WasmMemWrite(Inst, 65535, 'xx'));

  { імпорти: що видано, те й працює }
  AllowEnv := True;
  HostCalls := 0;
  Err := Boot('01 06 01 60 01 7F 01 7F 02 0D 01 03 65 6E 76 05 61 64 64 31 30 00 00 ' +
    '03 02 01 00 07 05 01 01 66 00 01 0A 08 01 06 00 20 00 10 00 0B', 1000);
  Check('імпорт: модуль створено, коли хост видав env.add10', Err = '');
  T := Run1('f', 5, R);
  Check('імпорт: f(5)=15 через хост, один виклик', (T = wtNone) and (R = 15) and (HostCalls = 1));
  AllowEnv := False;
  Err := Boot('01 06 01 60 01 7F 01 7F 02 0D 01 03 65 6E 76 05 61 64 64 31 30 00 00 ' +
    '03 02 01 00 07 05 01 01 66 00 01 0A 08 01 06 00 20 00 10 00 0B', 1000);
  Check('імпорт не видано: екземпляр не створюється', Pos('env.add10', Err) > 0);
  AllowEnv := True;

  { відхилення хибних модулів }
  Check('не модуль: відхилено', WasmLoad('hello world', M) <> '');
  Check('обірваний модуль: відхилено', WasmLoad(Hx(Head + '01 07 01 60'), M) <> '');
  Err := Load('01 04 01 60 00 00 03 02 01 00 0A 05 01 03 00 FE 0B', M);
  Check('невідома операція: відхилено з причиною', Pos('непідтримувана', Err) > 0);
  Err := Load('01 05 01 60 01 7E 00', M);
  Check('i64 у v0 відхилено з поясненням про i32', Pos('i32', Err) > 0);
  Err := Load('01 04 01 60 00 00 03 02 01 00 0A 06 01 04 00 02 40 0B', M);
  Check('функція без власного end відхилена', Err <> '');
  Err := Load('01 04 01 60 00 00 03 02 01 00 0A 07 01 05 00 0C 05 0B 0B', M);
  Check('br на неіснуючу мітку відхилено', Err <> '');
  Err := Load('01 04 01 60 00 00 03 02 01 00 0A 05 01 03 00 20 00', M);
  Check('локальна змінна поза межами відхилена', Err <> '');

  WriteLn('Перевірок: ', Checks, '; помилок: ', Failures);
  if Failures <> 0 then
    Halt(1);
  WriteLn('VY_WASM_SELFTEST_OK');
end.
