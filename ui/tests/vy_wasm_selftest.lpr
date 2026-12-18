{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  Самотест руш╕я WebAssembly (vy_wasm, ADR 0016/0032 K4). Модул╕ з╕брано вручну в байтах,
  щоб тест не залежав в╕д жодного комп╕лятора. Запуск: vy_wasm_selftest --selftest
}
{$mode objfpc}{$H+}
program vy_wasm_selftest;

uses
  SysUtils, vy_wasm;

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

function HostCall(Ctx: Pointer; Inst: Pointer; HostId: LongInt; Args: PQWord;
  NArgs: LongInt; out Res: QWord): TWasmTrap;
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

{ Створю╓ екземпляр з ус╕╓ю простотою; поверта╓ помилку або ''. }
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

function Run1(const Name: string; A: LongWord; out R: QWord): TWasmTrap;
var
  Has: Boolean;
begin
  Result := WasmInvoke(Inst, WasmFindExport(Inst.M, Name), [A], R, Has);
end;

function Run2(const Name: string; A, B: LongWord; out R: QWord): TWasmTrap;
var
  Has: Boolean;
begin
  Result := WasmInvoke(Inst, WasmFindExport(Inst.M, Name), [A, B], R, Has);
end;

function BinMod(const Ty, Op: string): string;
begin
  Result := '01 07 01 60 02 ' + Ty + ' ' + Ty + ' 01 ' + Ty + ' 03 02 01 00 07 05 01 01 66 00 00 ' +
    '0A 09 01 07 00 20 00 20 01 ' + Op + ' 0B';
end;

function ConvMod(const T1, T2, Op: string): string;
begin
  Result := '01 06 01 60 01 ' + T1 + ' 01 ' + T2 + ' 03 02 01 00 07 05 01 01 66 00 00 ' +
    '0A 07 01 05 00 20 00 ' + Op + ' 0B';
end;

function Bin(const Ty, Op: string; A, B: QWord; out R: QWord): TWasmTrap;
var
  Has: Boolean;
begin
  if Boot(BinMod(Ty, Op), 1000) <> '' then
    Exit(wtIndex);
  Result := WasmInvoke(Inst, WasmFindExport(Inst.M, 'f'), [A, B], R, Has);
end;

function Conv(const T1, T2, Op: string; A: QWord; out R: QWord): TWasmTrap;
var
  Has: Boolean;
begin
  if Boot(ConvMod(T1, T2, Op), 1000) <> '' then
    Exit(wtIndex);
  Result := WasmInvoke(Inst, WasmFindExport(Inst.M, 'f'), [A], R, Has);
end;

{ Один експортований i64.const. Encoded - р╕вно десять байт╕в SLEB128. }
function I64ConstModule(const Encoded: string): string;
begin
  Result := '01 05 01 60 00 01 7E 03 02 01 00 07 05 01 01 66 00 00 ' +
    '0A 0F 01 0D 00 42 ' + Encoded + ' 0B';
end;

var
  M: TWasmModule;
  R: QWord;
  Err: string;
  T: TWasmTrap;
  Has: Boolean;
  Back: AnsiString;
  Disp: string;

begin
  if (ParamCount < 1) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('vy_wasm_selftest --selftest');
    Halt(2);
  end;

  { add(a, b) }
  Err := Boot('01 07 01 60 02 7F 7F 01 7F 03 02 01 00 07 07 01 03 61 64 64 00 00 ' +
    '0A 09 01 07 00 20 00 20 01 6A 0B', 1000);
  Check('add: '#$CD#$CF#$C4#$D5#$CC#$D8' '#$DA#$C1#$D7#$C1#$CE#$D4#$C1#$D6#$D5#$A4#$D4#$D8#$D3#$D1' '#$CA' '#$D3#$D4#$D7#$CF#$D2#$C0#$A4#$D4#$D8#$D3#$D1'', Err = '');
  T := Run2('add', 40, 2, R);
  Check('add: 40+2=42', (T = wtNone) and (R = 42));
  T := Run2('add', $FFFFFFFF, 1, R);
  Check('add: '#$CF#$C2#$C7#$CF#$D2#$D4#$C1#$CE#$CE#$D1' '#$DA#$C1' 32 '#$C2#$A6#$D4#$C9'', (T = wtNone) and (R = 0));
  T := WasmInvoke(Inst, 99, [], R, Has);
  Check(#$D7#$C9#$CB#$CC#$C9#$CB' '#$CE#$C5#$A6#$D3#$CE#$D5#$C0#$DE#$CF#$A7' '#$C6#$D5#$CE#$CB#$C3#$A6#$A7': wtIndex', T = wtIndex);
  T := WasmInvoke(Inst, WasmFindExport(Inst.M, 'add'), [1], R, Has);
  Check(#$D7#$C9#$CB#$CC#$C9#$CB' '#$DA' '#$C8#$C9#$C2#$CE#$CF#$C0' '#$CB#$A6#$CC#$D8#$CB#$A6#$D3#$D4#$C0' '#$C1#$D2#$C7#$D5#$CD#$C5#$CE#$D4#$A6#$D7': wtIndex', T = wtIndex);

  { fib: рекурс╕я, if/else з результатом }
  Err := Boot('01 06 01 60 01 7F 01 7F 03 02 01 00 07 07 01 03 66 69 62 00 00 ' +
    '0A 1E 01 1C 00 20 00 41 02 48 04 7F 20 00 05 20 00 41 01 6B 10 00 ' +
    '20 00 41 02 6B 10 00 6A 0B 0B', 1000000);
  Check('fib: '#$CD#$CF#$C4#$D5#$CC#$D8' '#$D3#$D4#$D7#$CF#$D2#$C5#$CE#$CF'', Err = '');
  T := Run1('fib', 10, R);
  Check('fib(10)=55', (T = wtNone) and (R = 55));
  T := Run1('fib', 1, R);
  Check('fib(1)=1', (T = wtNone) and (R = 1));

  { сума 1..n: block, loop, br_if, br, локальна зм╕нна }
  Err := Boot('01 06 01 60 01 7F 01 7F 03 02 01 00 07 07 01 03 73 75 6D 00 00 ' +
    '0A 23 01 21 01 01 7F 02 40 03 40 20 00 45 0D 01 20 01 20 00 6A 21 01 ' +
    '20 00 41 01 6B 21 00 0C 00 0B 0B 20 01 0B', 1000000);
  Check('sum: '#$CD#$CF#$C4#$D5#$CC#$D8' '#$D3#$D4#$D7#$CF#$D2#$C5#$CE#$CF'', Err = '');
  T := Run1('sum', 100, R);
  Check('sum(100)=5050', (T = wtNone) and (R = 5050));
  T := Run1('sum', 0, R);
  Check('sum(0)=0: '#$D7#$C9#$C8#$A6#$C4' '#$DA' '#$C3#$C9#$CB#$CC#$D5' '#$CE#$C1' '#$D0#$C5#$D2#$DB#$CF#$CD#$D5' '#$CB#$CF#$CC#$A6'', (T = wtNone) and (R = 0));

  { неск╕нченний цикл зупиня╓ паливо }
  Err := Boot('01 04 01 60 00 00 03 02 01 00 07 08 01 04 73 70 69 6E 00 00 ' +
    '0A 09 01 07 00 03 40 0C 00 0B 0B', 10000);
  Check('spin: '#$CD#$CF#$C4#$D5#$CC#$D8' '#$D3#$D4#$D7#$CF#$D2#$C5#$CE#$CF'', Err = '');
  T := WasmInvoke(Inst, WasmFindExport(Inst.M, 'spin'), [], R, Has);
  Check('spin: '#$D0#$C1#$CC#$C9#$D7#$CF' '#$D7#$C9#$DE#$C5#$D2#$D0#$C1#$CE#$CF', '#$D3#$C9#$D3#$D4#$C5#$CD#$C1' '#$C4#$C1#$CC#$A6' '#$D6#$C9#$D7#$C1'', T = wtFuel);

  { unreachable й глибина }
  Err := Boot('01 04 01 60 00 00 03 02 01 00 07 05 01 01 75 00 00 0A 05 01 03 00 00 0B', 1000);
  T := WasmInvoke(Inst, WasmFindExport(Inst.M, 'u'), [], R, Has);
  Check('unreachable: trap', (Err = '') and (T = wtUnreachable));
  Err := Boot('01 04 01 60 00 00 03 02 01 00 07 05 01 01 72 00 00 0A 06 01 04 00 10 00 0B', 1000000);
  T := WasmInvoke(Inst, WasmFindExport(Inst.M, 'r'), [], R, Has);
  Check(#$D2#$C5#$CB#$D5#$D2#$D3#$A6#$D1' '#$C2#$C5#$DA' '#$CB#$A6#$CE#$C3#$D1': wtDepth, '#$C1' '#$CE#$C5' '#$CB#$D2#$C1#$C8'', (Err = '') and (T = wtDepth));

  { д╕лення }
  Err := Boot('01 07 01 60 02 7F 7F 01 7F 03 02 01 00 07 05 01 01 64 00 00 ' +
    '0A 09 01 07 00 20 00 20 01 6D 0B', 1000);
  Check('div: '#$CD#$CF#$C4#$D5#$CC#$D8' '#$D3#$D4#$D7#$CF#$D2#$C5#$CE#$CF'', Err = '');
  T := Run2('d', 7, 2, R);
  Check('div_s: 7/2=3', (T = wtNone) and (R = 3));
  T := Run2('d', $FFFFFFF9, 2, R);
  Check('div_s: -7/2=-3 ('#$C4#$CF' '#$CE#$D5#$CC#$D1')', (T = wtNone) and (R = $FFFFFFFD));
  T := Run2('d', 1, 0, R);
  Check('div_s: '#$C4#$A6#$CC#$C5#$CE#$CE#$D1' '#$CE#$C1' '#$CE#$D5#$CC#$D8'', T = wtDivZero);
  T := Run2('d', $80000000, $FFFFFFFF, R);
  Check('div_s: INT_MIN / -1 '#$D0#$C5#$D2#$C5#$D0#$CF#$D7#$CE#$C5#$CE#$CE#$D1'', T = wtOverflow);

  { пам'ять }
  Err := Boot('01 0B 02 60 01 7F 01 7F 60 02 7F 7F 00 03 03 02 00 01 05 03 01 00 01 ' +
    '07 0B 02 02 6C 64 00 00 02 73 74 00 01 ' +
    '0A 13 02 07 00 20 00 28 02 00 0B 09 00 20 00 20 01 36 02 00 0B ' +
    '0B 08 01 00 41 10 0B 02 48 69', 100000);
  Check(#$D0#$C1#$CD''''#$D1#$D4#$D8': '#$CD#$CF#$C4#$D5#$CC#$D8' '#$A6#$DA' '#$D3#$C5#$C7#$CD#$C5#$CE#$D4#$CF#$CD' '#$C4#$C1#$CE#$C9#$C8' '#$D3#$D4#$D7#$CF#$D2#$C5#$CE#$CF'', Err = '');
  T := Run1('ld', 16, R);
  Check(#$D3#$C5#$C7#$CD#$C5#$CE#$D4' '#$C4#$C1#$CE#$C9#$C8' "Hi" '#$CC#$C5#$D6#$C9#$D4#$D8' '#$DA#$C1' '#$C1#$C4#$D2#$C5#$D3#$CF#$C0' 16', (T = wtNone) and (R = $6948));
  T := Run2('st', 8, $DEADBEEF, R);
  T := Run1('ld', 8, R);
  Check('store/load: DEADBEEF', (T = wtNone) and (R = $DEADBEEF));
  T := Run1('ld', 65532, R);
  Check('load '#$CE#$C1' '#$CF#$D3#$D4#$C1#$CE#$CE#$A6#$C8' 4 '#$C2#$C1#$CA#$D4#$C1#$C8' '#$D3#$D4#$CF#$D2#$A6#$CE#$CB#$C9' '#$C4#$CF#$DA#$D7#$CF#$CC#$C5#$CE#$CF'', T = wtNone);
  T := Run1('ld', 65533, R);
  Check('load '#$DE#$C5#$D2#$C5#$DA' '#$CB#$CF#$D2#$C4#$CF#$CE' '#$D3#$D4#$CF#$D2#$A6#$CE#$CB#$C9': wtMemory', T = wtMemory);
  T := Run1('ld', 65536, R);
  Check('load '#$DA#$C1' '#$CD#$C5#$D6#$C5#$C0' '#$D0#$C1#$CD''''#$D1#$D4#$A6': wtMemory', T = wtMemory);
  T := Run1('ld', $FFFFFFFF, R);
  Check('load '#$DA#$C1' '#$C1#$C4#$D2#$C5#$D3#$CF#$C0' 2^32-1: wtMemory, '#$C2#$C5#$DA' '#$D0#$C5#$D2#$C5#$D0#$CF#$D7#$CE#$C5#$CE#$CE#$D1'', T = wtMemory);
  Check(#$C8#$CF#$D3#$D4' '#$DE#$C9#$D4#$C1#$A4' '#$D0#$C1#$CD''''#$D1#$D4#$D8' '#$CD#$CF#$C4#$D5#$CC#$D1'', WasmMemRead(Inst, 16, 2, Back) and (Back = 'Hi'));
  Check(#$C8#$CF#$D3#$D4' '#$CE#$C5' '#$DE#$C9#$D4#$C1#$A4' '#$D0#$CF#$DA#$C1' '#$D0#$C1#$CD''''#$D1#$D4#$D4#$C0'', not WasmMemRead(Inst, 65535, 2, Back));
  Check(#$C8#$CF#$D3#$D4' '#$D0#$C9#$DB#$C5' '#$D7' '#$D0#$C1#$CD''''#$D1#$D4#$D8' '#$CD#$CF#$C4#$D5#$CC#$D1'', WasmMemWrite(Inst, 20, 'ok'));
  Check(#$C8#$CF#$D3#$D4' '#$CE#$C5' '#$D0#$C9#$DB#$C5' '#$D0#$CF#$DA#$C1' '#$D0#$C1#$CD''''#$D1#$D4#$D4#$C0'', not WasmMemWrite(Inst, 65535, 'xx'));

  { ╕мпорти: що видано, те й працю╓ }
  AllowEnv := True;
  HostCalls := 0;
  Err := Boot('01 06 01 60 01 7F 01 7F 02 0D 01 03 65 6E 76 05 61 64 64 31 30 00 00 ' +
    '03 02 01 00 07 05 01 01 66 00 01 0A 08 01 06 00 20 00 10 00 0B', 1000);
  Check(#$A6#$CD#$D0#$CF#$D2#$D4': '#$CD#$CF#$C4#$D5#$CC#$D8' '#$D3#$D4#$D7#$CF#$D2#$C5#$CE#$CF', '#$CB#$CF#$CC#$C9' '#$C8#$CF#$D3#$D4' '#$D7#$C9#$C4#$C1#$D7' env.add10', Err = '');
  T := Run1('f', 5, R);
  Check(#$A6#$CD#$D0#$CF#$D2#$D4': f(5)=15 '#$DE#$C5#$D2#$C5#$DA' '#$C8#$CF#$D3#$D4', '#$CF#$C4#$C9#$CE' '#$D7#$C9#$CB#$CC#$C9#$CB'', (T = wtNone) and (R = 15) and (HostCalls = 1));
  AllowEnv := False;
  Err := Boot('01 06 01 60 01 7F 01 7F 02 0D 01 03 65 6E 76 05 61 64 64 31 30 00 00 ' +
    '03 02 01 00 07 05 01 01 66 00 01 0A 08 01 06 00 20 00 10 00 0B', 1000);
  Check(#$A6#$CD#$D0#$CF#$D2#$D4' '#$CE#$C5' '#$D7#$C9#$C4#$C1#$CE#$CF': '#$C5#$CB#$DA#$C5#$CD#$D0#$CC#$D1#$D2' '#$CE#$C5' '#$D3#$D4#$D7#$CF#$D2#$C0#$A4#$D4#$D8#$D3#$D1'', Pos('env.add10', Err) > 0);
  AllowEnv := True;

  { в╕дхилення хибних модул╕в }
  Check(#$CE#$C5' '#$CD#$CF#$C4#$D5#$CC#$D8': '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF'', WasmLoad('hello world', M) <> '');
  Check(#$CF#$C2#$A6#$D2#$D7#$C1#$CE#$C9#$CA' '#$CD#$CF#$C4#$D5#$CC#$D8': '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF'', WasmLoad(Hx(Head + '01 07 01 60'), M) <> '');
  Err := Load('00 80 80 80 80 08', M);
  Check('u32 '#$C4#$CF#$D7#$D6#$C9#$CE#$C1' custom-'#$D3#$C5#$CB#$C3#$A6#$A7' '#$D0#$CF#$CE#$C1#$C4' Int32 '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$C1'', Err <> '');
  Err := Load('01 04 01 60 00 00 03 02 01 00 0A 07 01 80 80 80 80 08 00', M);
  Check('u32 '#$C4#$CF#$D7#$D6#$C9#$CE#$C1' '#$D4#$A6#$CC#$C1' '#$C6#$D5#$CE#$CB#$C3#$A6#$A7' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$D1#$A4#$D4#$D8#$D3#$D1' '#$C2#$C5#$DA' '#$DA#$CE#$C1#$CB#$CF#$D7#$CF#$C7#$CF' '#$CF#$C2#$D2#$A6#$DA#$C1#$CE#$CE#$D1'',
    Pos(#$D4#$A6#$CC#$CF' '#$C6#$D5#$CE#$CB#$C3#$A6#$A7' '#$D7#$C9#$C8#$CF#$C4#$C9#$D4#$D8' '#$DA#$C1' '#$D3#$C5#$CB#$C3#$A6#$C0'', Err) > 0);
  Err := Load('01 04 01 60 00 00 03 02 01 00 0A 05 01 03 00 FE 0B', M);
  Check(#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C1' '#$CF#$D0#$C5#$D2#$C1#$C3#$A6#$D1': '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF' '#$DA' '#$D0#$D2#$C9#$DE#$C9#$CE#$CF#$C0'', Pos(#$CE#$C5#$D0#$A6#$C4#$D4#$D2#$C9#$CD#$D5#$D7#$C1#$CE#$C1'', Err) > 0);
  Err := Load('01 05 01 60 01 7D 00', M);
  Check('f32 '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF' '#$DA' '#$D0#$CF#$D1#$D3#$CE#$C5#$CE#$CE#$D1#$CD' '#$D0#$D2#$CF' i32/i64', Pos('i64', Err) > 0);
  Err := Load('01 04 01 60 00 00 03 02 01 00 0A 06 01 04 00 02 40 0B', M);
  Check(#$C6#$D5#$CE#$CB#$C3#$A6#$D1' '#$C2#$C5#$DA' '#$D7#$CC#$C1#$D3#$CE#$CF#$C7#$CF' end '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$C1'', Err <> '');
  Err := Load('01 04 01 60 00 00 03 02 01 00 0A 07 01 05 00 0C 05 0B 0B', M);
  Check('br '#$CE#$C1' '#$CE#$C5#$A6#$D3#$CE#$D5#$C0#$DE#$D5' '#$CD#$A6#$D4#$CB#$D5' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF'', Err <> '');
  Err := Load('01 04 01 60 00 00 03 02 01 00 0A 05 01 03 00 20 00', M);
  Check(#$CC#$CF#$CB#$C1#$CC#$D8#$CE#$C1' '#$DA#$CD#$A6#$CE#$CE#$C1' '#$D0#$CF#$DA#$C1' '#$CD#$C5#$D6#$C1#$CD#$C9' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$C1'', Err <> '');

  { ---- i64 ---- }
  T := Bin('7E', '7C', $FFFFFFFF, 1, R);
  Check('i64.add: 2^32-1 + 1 = 2^32 ('#$C2#$C5#$DA' '#$CF#$C2#$D2#$A6#$DA#$C1#$CE#$CE#$D1')', (T = wtNone) and (R = $100000000));
  T := Bin('7E', '7C', High(QWord), 1, R);
  Check('i64.add: '#$CF#$C2#$C7#$CF#$D2#$D4#$C1#$CE#$CE#$D1' '#$DA#$C1' 64 '#$C2#$A6#$D4#$C9'', (T = wtNone) and (R = 0));
  T := Bin('7E', '7E', $100000001, $100000001, R);
  Check('i64.mul: 64-'#$C2#$A6#$D4#$CE#$C9#$CA' '#$C4#$CF#$C2#$D5#$D4#$CF#$CB'', (T = wtNone) and (R = QWord($200000001)));
  T := Bin('7E', '7F', QWord(Int64(-7)), 2, R);
  Check('i64.div_s: -7/2=-3', (T = wtNone) and (Int64(R) = -3));
  T := Bin('7E', '7F', QWord(Low(Int64)), High(QWord), R);
  Check('i64.div_s: MIN / -1 '#$D0#$C5#$D2#$C5#$D0#$CF#$D7#$CE#$C5#$CE#$CE#$D1'', T = wtOverflow);
  T := Bin('7E', '7F', 1, 0, R);
  Check('i64.div_s: '#$C4#$A6#$CC#$C5#$CE#$CE#$D1' '#$CE#$C1' '#$CE#$D5#$CC#$D8'', T = wtDivZero);
  T := Bin('7E', '80', High(QWord), 2, R);
  Check('i64.div_u: '#$C2#$C5#$DA#$DA#$CE#$C1#$CB#$CF#$D7#$C5' '#$C4#$A6#$CC#$C5#$CE#$CE#$D1'', (T = wtNone) and (R = High(QWord) div 2));
  T := Bin('7E', '81', QWord(Int64(-7)), 2, R);
  Check('i64.rem_s: -7%2=-1', (T = wtNone) and (Int64(R) = -1));
  T := Bin('7E', '86', 1, 63, R);
  Check('i64.shl: 1<<63', (T = wtNone) and (R = QWord($8000000000000000)));
  T := Bin('7E', '86', 1, 64, R);
  Check('i64.shl: '#$DA#$D3#$D5#$D7' '#$C2#$C5#$D2#$C5#$D4#$D8#$D3#$D1' '#$DA#$C1' '#$CD#$CF#$C4#$D5#$CC#$C5#$CD' 64', (T = wtNone) and (R = 1));
  T := Bin('7E', '87', QWord(Int64(-8)), 1, R);
  Check('i64.shr_s: -8>>1=-4 ('#$C1#$D2#$C9#$C6#$CD#$C5#$D4#$C9#$DE#$CE#$C9#$CA')', (T = wtNone) and (Int64(R) = -4));
  T := Bin('7E', '88', QWord(Int64(-8)), 1, R);
  Check('i64.shr_u: '#$CC#$CF#$C7#$A6#$DE#$CE#$C9#$CA'', (T = wtNone) and (R = QWord(Int64(-8)) shr 1));
  T := Bin('7E', '89', QWord($8000000000000001), 1, R);
  Check('i64.rotl', (T = wtNone) and (R = 3));
  T := Bin('7E', '8A', 1, 1, R);
  Check('i64.rotr', (T = wtNone) and (R = QWord($8000000000000000)));
  T := Bin('7E', '53', QWord(Int64(-1)), 1, R);
  Check('i64.lt_s: -1 < 1', (T = wtNone) and (R = 1));
  T := Bin('7E', '54', QWord(Int64(-1)), 1, R);
  Check('i64.lt_u: -1 '#$D1#$CB' 2^64-1 '#$CE#$C5' '#$CD#$C5#$CE#$DB#$C5' 1', (T = wtNone) and (R = 0));
  T := Bin('7E', '51', $100000000, 0, R);
  Check('i64.eq '#$D7#$A6#$C4#$D2#$A6#$DA#$CE#$D1#$A4' 2^32 '#$D7#$A6#$C4' 0', (T = wtNone) and (R = 0));

  { ---- виправлен╕ й нов╕ i32-операц╕╖ ---- }
  T := Bin('7F', '75', $FFFFFFF8, 1, R);
  Check('i32.shr_s: -8>>1=0xFFFFFFFC', (T = wtNone) and (R = $FFFFFFFC));
  T := Bin('7F', '74', $80000000, 1, R);
  Check('i32.shl: '#$D3#$D4#$C1#$D2#$DB#$C9#$CA' '#$C2#$A6#$D4' '#$D7#$A6#$C4#$D3#$A6#$CB#$C1#$A4#$D4#$D8#$D3#$D1'', (T = wtNone) and (R = 0));
  T := Bin('7F', '77', $80000001, 1, R);
  Check('i32.rotl', (T = wtNone) and (R = 3));
  T := Bin('7F', '78', 1, 1, R);
  Check('i32.rotr', (T = wtNone) and (R = $80000000));

  { ---- перетворення ---- }
  T := Conv('7E', '7F', 'A7', $100000005, R);
  Check('i32.wrap_i64', (T = wtNone) and (R = 5));
  T := Conv('7F', '7E', 'AC', $FFFFFFFF, R);
  Check('i64.extend_i32_s: -1 '#$CC#$C9#$DB#$C1#$A4#$D4#$D8#$D3#$D1' -1', (T = wtNone) and (R = High(QWord)));
  T := Conv('7F', '7E', 'AD', $FFFFFFFF, R);
  Check('i64.extend_i32_u: 0xFFFFFFFF', (T = wtNone) and (R = $FFFFFFFF));
  T := Conv('7F', '7F', 'C0', $80, R);
  Check('i32.extend8_s: 0x80 -> 0xFFFFFF80', (T = wtNone) and (R = $FFFFFF80));
  T := Conv('7E', '7E', 'C4', $80000000, R);
  Check('i64.extend32_s: 0x80000000 -> 0xFFFFFFFF80000000', (T = wtNone) and (R = QWord($FFFFFFFF80000000)));
  T := Conv('7E', '7E', '7B', $F0F0, R);
  Check('i64.popcnt', (T = wtNone) and (R = 8));
  T := Conv('7E', '7E', '79', 1, R);
  Check('i64.clz(1)=63', (T = wtNone) and (R = 63));
  T := Conv('7F', '7F', '68', $100, R);
  Check('i32.ctz(0x100)=8', (T = wtNone) and (R = 8));

  { i64.const ╕з 6-байтовим LEB: 2^40 }
  Err := Boot('01 05 01 60 00 01 7E 03 02 01 00 07 05 01 01 63 00 00 ' +
    '0A 0B 01 09 00 42 80 80 80 80 80 20 0B', 1000);
  T := WasmInvoke(Inst, WasmFindExport(Inst.M, 'c'), [], R, Has);
  Check('i64.const 2^40', (Err = '') and (T = wtNone) and (R = QWord(1) shl 40));

  { Десятибайтов╕ padded SLEB128 дозволен╕, але десятий байт ма╓
    м╕стити лише б╕т 63 ╕ його коректне знакове розширення. }
  Err := Boot(I64ConstModule('80 80 80 80 80 80 80 80 80 00'), 1000);
  T := WasmInvoke(Inst, WasmFindExport(Inst.M, 'f'), [], R, Has);
  Check('i64.sleb64: padded positive zero '#$C4#$CF#$DA#$D7#$CF#$CC#$C5#$CE#$CF'',
    (Err = '') and (T = wtNone) and (R = 0));
  Err := Boot(I64ConstModule('FF FF FF FF FF FF FF FF FF 7F'), 1000);
  T := WasmInvoke(Inst, WasmFindExport(Inst.M, 'f'), [], R, Has);
  Check('i64.sleb64: padded negative -1 '#$C4#$CF#$DA#$D7#$CF#$CC#$C5#$CE#$CF'',
    (Err = '') and (T = wtNone) and (R = High(QWord)));
  Err := Load(I64ConstModule('80 80 80 80 80 80 80 80 80 01'), M);
  Check('i64.sleb64: '#$C4#$C5#$D3#$D1#$D4#$C9#$CA' '#$C2#$C1#$CA#$D4' '#$DA' '#$D7#$D4#$D2#$C1#$D4#$CF#$C0' '#$DA#$CE#$C1#$CB#$C1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Err <> '');
  Err := Load(I64ConstModule('FF FF FF FF FF FF FF FF FF 7E'), M);
  Check('i64.sleb64: '#$D3#$D5#$D0#$C5#$D2#$C5#$DE#$CC#$C9#$D7#$C5' '#$DA#$CE#$C1#$CB#$CF#$D7#$C5' '#$D2#$CF#$DA#$DB#$C9#$D2#$C5#$CE#$CE#$D1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Err <> '');
  Err := Load(I64ConstModule('80 80 80 80 80 80 80 80 80 02'), M);
  Check('i64.sleb64: '#$DA#$C1#$CA#$D7#$A6' '#$D3#$D4#$C1#$D2#$DB#$A6' '#$C2#$A6#$D4#$C9' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$C0#$D4#$D8#$D3#$D1'', Err <> '');

  { i64 у пам'ят╕: store, load, load32_s }
  Err := Boot('01 0B 02 60 02 7F 7E 00 60 01 7F 01 7E 03 04 03 00 01 01 05 03 01 00 01 ' +
    '07 10 03 02 73 74 00 00 02 6C 64 00 01 02 6C 73 00 02 ' +
    '0A 1B 03 09 00 20 00 20 01 37 03 00 0B 07 00 20 00 29 03 00 0B 07 00 20 00 34 02 00 0B', 1000);
  Check('i64 '#$D0#$C1#$CD''''#$D1#$D4#$D8': '#$CD#$CF#$C4#$D5#$CC#$D8' '#$D3#$D4#$D7#$CF#$D2#$C5#$CE#$CF'', Err = '');
  T := WasmInvoke(Inst, WasmFindExport(Inst.M, 'st'), [8, QWord($0123456789ABCDEF)], R, Has);
  T := WasmInvoke(Inst, WasmFindExport(Inst.M, 'ld'), [8], R, Has);
  Check('i64.store/load: 0123456789ABCDEF', (T = wtNone) and (R = QWord($0123456789ABCDEF)));
  Check('i64.store: '#$D0#$CF#$D2#$D1#$C4#$CF#$CB' '#$C2#$C1#$CA#$D4#$A6#$D7' little-endian', Inst.Mem[8] = $EF);
  T := WasmInvoke(Inst, WasmFindExport(Inst.M, 'st'), [16, QWord($80000000)], R, Has);
  T := WasmInvoke(Inst, WasmFindExport(Inst.M, 'ls'), [16], R, Has);
  Check('i64.load32_s '#$D2#$CF#$DA#$DB#$C9#$D2#$C0#$A4' '#$DA#$CE#$C1#$CB'', (T = wtNone) and (R = QWord($FFFFFFFF80000000)));
  T := WasmInvoke(Inst, WasmFindExport(Inst.M, 'ld'), [65529], R, Has);
  Check('i64.load '#$DE#$C5#$D2#$C5#$DA' '#$CB#$CF#$D2#$C4#$CF#$CE' '#$D3#$D4#$CF#$D2#$A6#$CE#$CB#$C9': wtMemory', T = wtMemory);
  T := WasmInvoke(Inst, WasmFindExport(Inst.M, 'ld'), [65528], R, Has);
  Check('i64.load '#$CE#$C1' '#$CF#$D3#$D4#$C1#$CE#$CE#$A6#$C8' 8 '#$C2#$C1#$CA#$D4#$C1#$C8' '#$C4#$CF#$DA#$D7#$CF#$CC#$C5#$CE#$CF'', T = wtNone);

  { ---- call_indirect ---- }
  Disp := '01 0A 02 60 00 01 7F 60 01 7F 01 7F 03 05 04 00 00 01 01 04 04 01 70 00 04 ' +
    '07 05 01 01 64 00 03 09 09 01 00 41 00 0B 03 00 01 02 ' +
    '0A 1B 04 04 00 41 07 0B 04 00 41 09 0B 07 00 20 00 41 01 6A 0B 07 00 20 00 11 00 00 0B';
  Err := Boot(Disp, 1000);
  Check('call_indirect: '#$CD#$CF#$C4#$D5#$CC#$D8' '#$A6#$DA' '#$D4#$C1#$C2#$CC#$C9#$C3#$C5#$C0' '#$D3#$D4#$D7#$CF#$D2#$C5#$CE#$CF'', Err = '');
  T := WasmInvoke(Inst, WasmFindExport(Inst.M, 'd'), [0], R, Has);
  Check('call_indirect: '#$C5#$CC#$C5#$CD#$C5#$CE#$D4' 0 -> 7', (T = wtNone) and (R = 7));
  T := WasmInvoke(Inst, WasmFindExport(Inst.M, 'd'), [1], R, Has);
  Check('call_indirect: '#$C5#$CC#$C5#$CD#$C5#$CE#$D4' 1 -> 9', (T = wtNone) and (R = 9));
  T := WasmInvoke(Inst, WasmFindExport(Inst.M, 'd'), [2], R, Has);
  Check('call_indirect: '#$A6#$CE#$DB#$C9#$CA' '#$D0#$A6#$C4#$D0#$C9#$D3' -> wtSig', T = wtSig);
  T := WasmInvoke(Inst, WasmFindExport(Inst.M, 'd'), [3], R, Has);
  Check('call_indirect: '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$C5#$CC#$C5#$CD#$C5#$CE#$D4' -> wtIndex', T = wtIndex);
  T := WasmInvoke(Inst, WasmFindExport(Inst.M, 'd'), [4], R, Has);
  Check('call_indirect: '#$A6#$CE#$C4#$C5#$CB#$D3' '#$D0#$CF#$DA#$C1' '#$D4#$C1#$C2#$CC#$C9#$C3#$C5#$C0' -> wtIndex', T = wtIndex);
  T := WasmInvoke(Inst, WasmFindExport(Inst.M, 'd'), [$FFFFFFFF], R, Has);
  Check('call_indirect: '#$A6#$CE#$C4#$C5#$CB#$D3' 2^32-1 -> wtIndex, '#$CE#$C5' '#$CB#$D2#$C1#$C8'', T = wtIndex);
  Err := Load(StringReplace(Disp, '04 04 01 70 00 04', '04 04 01 70 00 01', []), M);
  Check(#$C5#$CC#$C5#$CD#$C5#$CE#$D4' '#$D0#$CF#$DA#$C1' '#$D4#$C1#$C2#$CC#$C9#$C3#$C5#$C0' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF' '#$D0#$D2#$C9' '#$DA#$C1#$D7#$C1#$CE#$D4#$C1#$D6#$C5#$CE#$CE#$A6'', Err <> '');
  Err := Load('01 05 01 60 00 01 7F 03 02 01 00 0A 08 01 06 00 41 00 11 00 00 0B', M);
  Check('call_indirect '#$C2#$C5#$DA' '#$D4#$C1#$C2#$CC#$C9#$C3#$A6' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF'', Err <> '');

  { Гарячий цикл руш╕я: точна ц╕на палива, злит╕ ╕нструкц╕╖, швидк╕ шляхи пам'ят╕.
    Числа 44 ╕ 1208 взято з першо╖ (пов╕льно╖) верс╕╖ руш╕я: розб╕жн╕сть означа╓,
    що оптим╕зац╕я зм╕нила обл╕к палива або повед╕нку. }
  Err := Boot('01 06 01 60 01 7F 01 7F 03 02 01 00 07 05 01 01 66 00 00 0A 23 01 21 01 01 7F ' +
    '02 40 03 40 20 00 45 0D 01 20 01 20 00 6A 21 01 20 00 41 01 6B 21 00 0C 00 0B 0B 20 01 0B', 100000);
  Check(#$C3#$C9#$CB#$CC': '#$CD#$CF#$C4#$D5#$CC#$D8' '#$D3#$D4#$D7#$CF#$D2#$C5#$CE#$CF'', Err = '');
  Inst.Fuel := 100000;
  T := Run1('f', 100, R);
  Check(#$C3#$C9#$CB#$CC': '#$D3#$D5#$CD#$C1' 1..100 = 5050', (T = wtNone) and (R = 5050));
  Inst.Fuel := 1208;
  T := Run1('f', 100, R);
  Check(#$C3#$C9#$CB#$CC': '#$CE#$C1' 100 '#$A6#$D4#$C5#$D2#$C1#$C3#$A6#$CA' '#$D7#$C9#$D3#$D4#$C1#$DE#$C1#$A4' 1208 '#$D0#$C1#$CC#$C9#$D7#$C1'', (T = wtNone) and (R = 5050));
  Inst.Fuel := 1207;
  T := Run1('f', 100, R);
  Check(#$C3#$C9#$CB#$CC': 1207 '#$D0#$C1#$CC#$C9#$D7#$C1' '#$D7#$D6#$C5' '#$CD#$C1#$CC#$CF' ('#$CF#$C2#$CC#$A6#$CB' '#$D4#$CF#$DE#$CE#$C9#$CA')', T = wtFuel);
  Inst.Fuel := 44;
  T := Run1('f', 3, R);
  Check(#$C3#$C9#$CB#$CC': 3 '#$A6#$D4#$C5#$D2#$C1#$C3#$A6#$A7', '#$D2#$A6#$D7#$CE#$CF' 44', (T = wtNone) and (R = 6));
  Inst.Fuel := 43;
  T := Run1('f', 3, R);
  Check(#$C3#$C9#$CB#$CC': 3 '#$A6#$D4#$C5#$D2#$C1#$C3#$A6#$A7', 43 '#$CD#$C1#$CC#$CF'', T = wtFuel);
  Err := Boot('01 06 01 60 01 7F 01 7F 03 02 01 00 07 05 01 01 66 00 00 0A 1D 01 1B 01 01 7F ' +
    '20 00 41 03 6C 41 E4 00 6A 20 00 73 20 00 41 FF 01 71 6B 21 01 20 01 0B', 1000);
  Inst.Fuel := 1000;
  T := Run1('f', 1000, R);
  Check(#$C1#$D2#$C9#$C6#$CD#$C5#$D4#$C9#$CB#$C1' '#$DA' '#$C2#$C1#$C7#$C1#$D4#$CF#$C2#$C1#$CA#$D4#$CF#$D7#$C9#$CD#$C9' '#$D3#$D4#$C1#$CC#$C9#$CD#$C9': 3852', (Err = '') and (T = wtNone) and (R = 3852));
  Err := Boot('01 06 01 60 01 7F 01 7F 03 02 01 00 05 03 01 00 01 07 05 01 01 66 00 00 ' +
    '0A 13 01 11 00 41 08 20 00 36 02 00 41 08 28 02 00 41 01 6A 0B', 1000);
  Inst.Fuel := 1000;
  T := Run1('f', 41, R);
  Check('i32.store + i32.load: 41 -> 42', (Err = '') and (T = wtNone) and (R = 42));
  Err := Boot('01 06 01 60 01 7F 01 7F 03 02 01 00 05 03 01 00 01 07 05 01 01 66 00 00 ' +
    '0A 0D 01 0B 00 20 00 41 07 36 02 00 41 00 0B', 1000);
  Inst.Fuel := 1000;
  T := Run1('f', 65532, R);
  Check('i32.store '#$D7' '#$CF#$D3#$D4#$C1#$CE#$CE#$A6' '#$DE#$CF#$D4#$C9#$D2#$C9' '#$C2#$C1#$CA#$D4#$C9' '#$D0#$C1#$CD''''#$D1#$D4#$A6'', (Err = '') and (T = wtNone));
  Inst.Fuel := 1000;
  T := Run1('f', 65533, R);
  Check('i32.store '#$DA#$C1' '#$CD#$C5#$D6#$C5#$C0' '#$D0#$C1#$CD''''#$D1#$D4#$A6' -> wtMemory', T = wtMemory);
  Inst.Fuel := 1000;
  T := Run1('f', $FFFFFFFF, R);
  Check('i32.store '#$DA#$C1' '#$C1#$C4#$D2#$C5#$D3#$CF#$C0' 2^32-1 -> wtMemory, '#$CE#$C5' '#$CB#$D2#$C1#$C8'', T = wtMemory);

  WriteLn(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': ', Checks, '; '#$D0#$CF#$CD#$C9#$CC#$CF#$CB': ', Failures);
  if Failures <> 0 then
    Halt(1);
  WriteLn('VY_WASM_SELFTEST_OK');
end.
