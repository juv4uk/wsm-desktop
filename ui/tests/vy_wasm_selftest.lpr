{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  Самотест рушія WebAssembly (vy_wasm, ADR 0016/0032 K4). Модулі зібрано вручну в байтах,
  щоб тест не залежав від жодного компілятора. Запуск: vy_wasm_selftest --selftest
}
{$mode fpc}{$H+}{$CODEPAGE UTF8}
program vy_wasm_selftest;

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, vy_wasm_types, vy_wasm_load, vy_wasm_exec, vy_wasm;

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
  Hx := '';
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
      Hx := Hx + Char(V);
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
  Resolver := -1;
  if AllowEnv and (ModName = 'env') and (Name = 'add10') then
    Resolver := 7;
end;

function HostCall(Ctx: Pointer; Inst: Pointer; HostId: LongInt; Args: PQWord;
  NArgs: LongInt; var Res: QWord): TWasmTrap;
begin
  Inc(HostCalls);
  Res := 0;
  HostCall := wtNone;
  if (HostId = 7) and (NArgs = 1) then
    Res := Args^ + 10
  else
    HostCall := wtHost;
end;

function Load(const Hex: string; var M: TWasmModule): string;
begin
  Load := WasmLoad(Hx(Head + Hex), M);
end;

{ Створює екземпляр з усією простотою; повертає помилку або ''. }
var
  Inst: TWasmInst;

function Boot(const Hex: string; Fuel: Int64): string;
var
  M: TWasmModule;
begin
  Boot := Load(Hex, M);
  if Boot <> '' then
    Exit;
  Boot := WasmInstantiate(M, Inst, @Resolver, @HostCall, nil, Fuel, 0);
end;

function Run1(const Name: string; A: LongWord; var R: QWord): TWasmTrap;
var
  Has: Boolean;
begin
  Run1 := WasmInvoke(Inst, WasmFindExport(Inst.M, Name), [A], R, Has);
end;

function Run2(const Name: string; A, B: LongWord; var R: QWord): TWasmTrap;
var
  Has: Boolean;
begin
  Run2 := WasmInvoke(Inst, WasmFindExport(Inst.M, Name), [A, B], R, Has);
end;

function BinMod(const Ty, Op: string): string;
begin
  BinMod := '01 07 01 60 02 ' + Ty + ' ' + Ty + ' 01 ' + Ty + ' 03 02 01 00 07 05 01 01 66 00 00 ' +
    '0A 09 01 07 00 20 00 20 01 ' + Op + ' 0B';
end;

function ConvMod(const T1, T2, Op: string): string;
begin
  ConvMod := '01 06 01 60 01 ' + T1 + ' 01 ' + T2 + ' 03 02 01 00 07 05 01 01 66 00 00 ' +
    '0A 07 01 05 00 20 00 ' + Op + ' 0B';
end;

function Bin(const Ty, Op: string; A, B: QWord; var R: QWord): TWasmTrap;
var
  Has: Boolean;
begin
  if Boot(BinMod(Ty, Op), 1000) <> '' then
  begin
    Bin := wtIndex;
    Exit;
  end;
  Bin := WasmInvoke(Inst, WasmFindExport(Inst.M, 'f'), [A, B], R, Has);
end;

function Conv(const T1, T2, Op: string; A: QWord; var R: QWord): TWasmTrap;
var
  Has: Boolean;
begin
  if Boot(ConvMod(T1, T2, Op), 1000) <> '' then
  begin
    Conv := wtIndex;
    Exit;
  end;
  Conv := WasmInvoke(Inst, WasmFindExport(Inst.M, 'f'), [A], R, Has);
end;

{ Один експортований i64.const. Encoded - рівно десять байтів SLEB128. }
function I64ConstModule(const Encoded: string): string;
begin
  I64ConstModule := '01 05 01 60 00 01 7E 03 02 01 00 07 05 01 01 66 00 00 ' +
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
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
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

  { Прямий виклик короткої leaf-функції: той самий шаблон, що й у ModCalls бенчмарка. }
  Err := Boot('01 06 01 60 01 7F 01 7F 03 03 02 00 00 ' +
    '07 07 01 03 72 75 6E 00 01 ' +
    '0A 10 02 07 00 20 00 41 01 6A 0B 06 00 20 00 10 00 0B', 1000);
  Check('direct leaf add: модуль створено', Err = '');
  T := Run1('run', 41, R);
  Check('direct leaf add: 41+1=42', (T = wtNone) and (R = 42));
  T := Run1('run', $FFFFFFFF, R);
  Check('direct leaf add: обгортання за 32 біти', (T = wtNone) and (R = 0));

  { Вісім одиниць палива вистачають рівно на wrapper (3) і leaf (4). }
  Err := Boot('01 06 01 60 01 7F 01 7F 03 03 02 00 00 ' +
    '07 07 01 03 72 75 6E 00 01 ' +
    '0A 10 02 07 00 20 00 41 01 6A 0B 06 00 20 00 10 00 0B', 8);
  Check('direct leaf add: точний паливний модуль створено', Err = '');
  T := Run1('run', 41, R);
  Check('direct leaf add: точне паливо, лишається 1', (T = wtNone) and (R = 42) and (Inst.Fuel = 1));

  { За чотирьох одиниць на вході в callee повний шлях має зупинитися на нулі. }
  Err := Boot('01 06 01 60 01 7F 01 7F 03 03 02 00 00 ' +
    '07 07 01 03 72 75 6E 00 01 ' +
    '0A 10 02 07 00 20 00 41 01 6A 0B 06 00 20 00 10 00 0B', 6);
  Check('direct leaf add: обмежений паливний модуль створено', Err = '');
  T := Run1('run', 41, R);
  Check('direct leaf add: мале паливо зберігає wtFuel', (T = wtFuel) and (Inst.Fuel = 0));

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
  Check('сегмент даних "Hi" лежить за адресою 16', (T = wtNone) and (R = $6948));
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
  Err := Load('00 80 80 80 80 08', M);
  Check('u32 довжина custom-секції понад Int32 відхилена', Err <> '');
  Err := Load('01 04 01 60 00 00 03 02 01 00 0A 07 01 80 80 80 80 08 00', M);
  Check('u32 довжина тіла функції перевіряється без знакового обрізання',
    Pos('тіло функції виходить за секцію', Err) > 0);
  Err := Load('01 04 01 60 00 00 03 02 01 00 0A 05 01 03 00 FE 0B', M);
  Check('невідома операція: відхилено з причиною', Pos('непідтримувана', Err) > 0);
  { f32/f64 у таблиці типів не валять завантаження: закріплений FPC 3.3.1 для
    wasip1 тягне float-процедури RTL, яких програма не викликає. Виконання
    лишається i32/i64, тож виклик float-функції мусить дати wtFloat. }
  Err := Load('01 05 01 60 01 7D 00', M);
  Check('f32 у таблиці типів: завантаження не відмовляє', Err = '');
  Err := Boot('01 05 01 60 01 7D 00 03 02 01 00 07 05 01 01 66 00 00 ' +
    '0A 04 01 02 00 0B', 1000);
  Check('f32-функція: екземпляр створюється', Err = '');
  T := Run1('f', 0, R);
  Check('f32-функція: виклик дає wtFloat, а не виконується', T = wtFloat);
  Check('f32-функція: причина називає float',
    Pos('float', WasmTrapText(wtFloat)) > 0);
  { Посилання (funcref $70, externref $6F) і ref.null у глобальній зміні —
    та сама історія: їх тягне RTL, програма їх не викликає. Модуль мусить
    завантажуватися, звичайна функція в ньому — працювати, а виклик
    функції з reference-параметром — давати wtFloat. }
  Err := Boot('01 09 02 60 01 6F 00 60 00 01 7F 03 03 02 00 01 ' +
    '06 06 01 6F 01 D0 6F 0B 07 09 02 01 66 00 00 01 67 00 01 ' +
    '0A 09 02 02 00 0B 04 00 41 01 0B', 1000);
  Check('externref у типі й ref.null у глобальній: модуль створюється', Err = '');
  T := WasmInvoke(Inst, WasmFindExport(Inst.M, 'g'), [], R, Has);
  Check('reference-модуль: звичайна функція працює', (T = wtNone) and (R = 1));
  T := Run1('f', 0, R);
  Check('externref-функція: виклик дає wtFloat', T = wtFloat);
  { Bulk memory ($FC): RTL для wasip1 будує memcpy/memset на memory.copy і
    memory.fill. Модуль нижче спершу заливає 4 байти значенням 42, потім
    копіює їх на зсув 8 і читає байт зі зсуву 8 — мусить бути 42. }
  Err := Boot('01 05 01 60 00 01 7F 03 02 01 00 05 03 01 00 01 ' +
    '07 05 01 01 66 00 00 0A 1C 01 1A ' +
    '00 41 00 41 2A 41 04 FC 0B 00 ' +
    '41 08 41 00 41 04 FC 0A 00 00 ' +
    '41 08 2D 00 00 0B', 1000);
  Check('bulk memory: модуль створюється', Err = '');
  T := WasmInvoke(Inst, WasmFindExport(Inst.M, 'f'), [], R, Has);
  Check('memory.fill + memory.copy: байт на зсуві 8 = 42', (T = wtNone) and (R = 42));
  { Той самий модуль, але fill за межею сторінки: мусить бути wtMemory. }
  Err := Boot('01 05 01 60 00 01 7F 03 02 01 00 05 03 01 00 01 ' +
    '07 05 01 01 66 00 00 0A 14 01 12 ' +
    '00 41 FE FF 03 41 2A 41 04 FC 0B 00 41 00 2D 00 00 0B', 1000);
  Check('bulk memory: модуль за межею створюється', Err = '');
  T := WasmInvoke(Inst, WasmFindExport(Inst.M, 'f'), [], R, Has);
  Check('memory.fill за межею сторінки -> wtMemory', T = wtMemory);
  Err := Load('01 04 01 60 00 00 03 02 01 00 0A 06 01 04 00 02 40 0B', M);
  Check('функція без власного end відхилена', Err <> '');
  Err := Load('01 04 01 60 00 00 03 02 01 00 0A 07 01 05 00 0C 05 0B 0B', M);
  Check('br на неіснуючу мітку відхилено', Err <> '');
  Err := Load('01 04 01 60 00 00 03 02 01 00 0A 05 01 03 00 20 00', M);
  Check('локальна змінна поза межами відхилена', Err <> '');

  { ---- i64 ---- }
  T := Bin('7E', '7C', $FFFFFFFF, 1, R);
  Check('i64.add: 2^32-1 + 1 = 2^32 (без обрізання)', (T = wtNone) and (R = $100000000));
  T := Bin('7E', '7C', High(QWord), 1, R);
  Check('i64.add: обгортання за 64 біти', (T = wtNone) and (R = 0));
  T := Bin('7E', '7E', $100000001, $100000001, R);
  Check('i64.mul: 64-бітний добуток', (T = wtNone) and (R = QWord($200000001)));
  T := Bin('7E', '7F', QWord(Int64(-7)), 2, R);
  Check('i64.div_s: -7/2=-3', (T = wtNone) and (Int64(R) = -3));
  T := Bin('7E', '7F', QWord(Low(Int64)), High(QWord), R);
  Check('i64.div_s: MIN / -1 переповнення', T = wtOverflow);
  T := Bin('7E', '7F', 1, 0, R);
  Check('i64.div_s: ділення на нуль', T = wtDivZero);
  T := Bin('7E', '80', High(QWord), 2, R);
  Check('i64.div_u: беззнакове ділення', (T = wtNone) and (R = High(QWord) div 2));
  T := Bin('7E', '81', QWord(Int64(-7)), 2, R);
  Check('i64.rem_s: -7%2=-1', (T = wtNone) and (Int64(R) = -1));
  T := Bin('7E', '86', 1, 63, R);
  Check('i64.shl: 1<<63', (T = wtNone) and (R = QWord($8000000000000000)));
  T := Bin('7E', '86', 1, 64, R);
  Check('i64.shl: зсув береться за модулем 64', (T = wtNone) and (R = 1));
  T := Bin('7E', '87', QWord(Int64(-8)), 1, R);
  Check('i64.shr_s: -8>>1=-4 (арифметичний)', (T = wtNone) and (Int64(R) = -4));
  T := Bin('7E', '88', QWord(Int64(-8)), 1, R);
  Check('i64.shr_u: логічний', (T = wtNone) and (R = QWord(Int64(-8)) shr 1));
  T := Bin('7E', '89', QWord($8000000000000001), 1, R);
  Check('i64.rotl', (T = wtNone) and (R = 3));
  T := Bin('7E', '8A', 1, 1, R);
  Check('i64.rotr', (T = wtNone) and (R = QWord($8000000000000000)));
  T := Bin('7E', '53', QWord(Int64(-1)), 1, R);
  Check('i64.lt_s: -1 < 1', (T = wtNone) and (R = 1));
  T := Bin('7E', '54', QWord(Int64(-1)), 1, R);
  Check('i64.lt_u: -1 як 2^64-1 не менше 1', (T = wtNone) and (R = 0));
  T := Bin('7E', '51', $100000000, 0, R);
  Check('i64.eq відрізняє 2^32 від 0', (T = wtNone) and (R = 0));

  { ---- виправлені й нові i32-операції ---- }
  T := Bin('7F', '75', $FFFFFFF8, 1, R);
  Check('i32.shr_s: -8>>1=0xFFFFFFFC', (T = wtNone) and (R = $FFFFFFFC));
  T := Bin('7F', '74', $80000000, 1, R);
  Check('i32.shl: старший біт відсікається', (T = wtNone) and (R = 0));
  T := Bin('7F', '77', $80000001, 1, R);
  Check('i32.rotl', (T = wtNone) and (R = 3));
  T := Bin('7F', '78', 1, 1, R);
  Check('i32.rotr', (T = wtNone) and (R = $80000000));

  { ---- перетворення ---- }
  T := Conv('7E', '7F', 'A7', $100000005, R);
  Check('i32.wrap_i64', (T = wtNone) and (R = 5));
  T := Conv('7F', '7E', 'AC', $FFFFFFFF, R);
  Check('i64.extend_i32_s: -1 лишається -1', (T = wtNone) and (R = High(QWord)));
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

  { i64.const із 6-байтовим LEB: 2^40 }
  Err := Boot('01 05 01 60 00 01 7E 03 02 01 00 07 05 01 01 63 00 00 ' +
    '0A 0B 01 09 00 42 80 80 80 80 80 20 0B', 1000);
  T := WasmInvoke(Inst, WasmFindExport(Inst.M, 'c'), [], R, Has);
  Check('i64.const 2^40', (Err = '') and (T = wtNone) and (R = QWord(1) shl 40));

  { Десятибайтові padded SLEB128 дозволені, але десятий байт має
    містити лише біт 63 і його коректне знакове розширення. }
  Err := Boot(I64ConstModule('80 80 80 80 80 80 80 80 80 00'), 1000);
  T := WasmInvoke(Inst, WasmFindExport(Inst.M, 'f'), [], R, Has);
  Check('i64.sleb64: padded positive zero дозволено',
    (Err = '') and (T = wtNone) and (R = 0));
  Err := Boot(I64ConstModule('FF FF FF FF FF FF FF FF FF 7F'), 1000);
  T := WasmInvoke(Inst, WasmFindExport(Inst.M, 'f'), [], R, Has);
  Check('i64.sleb64: padded negative -1 дозволено',
    (Err = '') and (T = wtNone) and (R = High(QWord)));
  Err := Load(I64ConstModule('80 80 80 80 80 80 80 80 80 01'), M);
  Check('i64.sleb64: десятий байт з втратою знака відхиляється', Err <> '');
  Err := Load(I64ConstModule('FF FF FF FF FF FF FF FF FF 7E'), M);
  Check('i64.sleb64: суперечливе знакове розширення відхиляється', Err <> '');
  Err := Load(I64ConstModule('80 80 80 80 80 80 80 80 80 02'), M);
  Check('i64.sleb64: зайві старші біти відхиляються', Err <> '');

  { i64 у пам'яті: store, load, load32_s }
  Err := Boot('01 0B 02 60 02 7F 7E 00 60 01 7F 01 7E 03 04 03 00 01 01 05 03 01 00 01 ' +
    '07 10 03 02 73 74 00 00 02 6C 64 00 01 02 6C 73 00 02 ' +
    '0A 1B 03 09 00 20 00 20 01 37 03 00 0B 07 00 20 00 29 03 00 0B 07 00 20 00 34 02 00 0B', 1000);
  Check('i64 пам''ять: модуль створено', Err = '');
  T := WasmInvoke(Inst, WasmFindExport(Inst.M, 'st'), [8, QWord($0123456789ABCDEF)], R, Has);
  T := WasmInvoke(Inst, WasmFindExport(Inst.M, 'ld'), [8], R, Has);
  Check('i64.store/load: 0123456789ABCDEF', (T = wtNone) and (R = QWord($0123456789ABCDEF)));
  { Адреса wasm A лежить у I.Mem[A + 1]: рядок 1-базовий, пам'ять - ні. }
  Check('i64.store: порядок байтів little-endian', Inst.Mem[8 + 1] = $EF);
  T := WasmInvoke(Inst, WasmFindExport(Inst.M, 'st'), [16, QWord($80000000)], R, Has);
  T := WasmInvoke(Inst, WasmFindExport(Inst.M, 'ls'), [16], R, Has);
  Check('i64.load32_s розширює знак', (T = wtNone) and (R = QWord($FFFFFFFF80000000)));
  T := WasmInvoke(Inst, WasmFindExport(Inst.M, 'ld'), [65529], R, Has);
  Check('i64.load через кордон сторінки: wtMemory', T = wtMemory);
  T := WasmInvoke(Inst, WasmFindExport(Inst.M, 'ld'), [65528], R, Has);
  Check('i64.load на останніх 8 байтах дозволено', T = wtNone);

  { ---- call_indirect ---- }
  Disp := '01 0A 02 60 00 01 7F 60 01 7F 01 7F 03 05 04 00 00 01 01 04 04 01 70 00 04 ' +
    '07 05 01 01 64 00 03 09 09 01 00 41 00 0B 03 00 01 02 ' +
    '0A 1B 04 04 00 41 07 0B 04 00 41 09 0B 07 00 20 00 41 01 6A 0B 07 00 20 00 11 00 00 0B';
  Err := Boot(Disp, 1000);
  Check('call_indirect: модуль із таблицею створено', Err = '');
  T := WasmInvoke(Inst, WasmFindExport(Inst.M, 'd'), [0], R, Has);
  Check('call_indirect: елемент 0 -> 7', (T = wtNone) and (R = 7));
  T := WasmInvoke(Inst, WasmFindExport(Inst.M, 'd'), [1], R, Has);
  Check('call_indirect: елемент 1 -> 9', (T = wtNone) and (R = 9));
  T := WasmInvoke(Inst, WasmFindExport(Inst.M, 'd'), [2], R, Has);
  Check('call_indirect: інший підпис -> wtSig', T = wtSig);
  T := WasmInvoke(Inst, WasmFindExport(Inst.M, 'd'), [3], R, Has);
  Check('call_indirect: порожній елемент -> wtIndex', T = wtIndex);
  T := WasmInvoke(Inst, WasmFindExport(Inst.M, 'd'), [4], R, Has);
  Check('call_indirect: індекс поза таблицею -> wtIndex', T = wtIndex);
  T := WasmInvoke(Inst, WasmFindExport(Inst.M, 'd'), [$FFFFFFFF], R, Has);
  Check('call_indirect: індекс 2^32-1 -> wtIndex, не крах', T = wtIndex);
  Err := Load(StringReplace(Disp, '04 04 01 70 00 04', '04 04 01 70 00 01', []), M);
  Check('елемент поза таблицею відхилено при завантаженні', Err <> '');
  Err := Load('01 05 01 60 00 01 7F 03 02 01 00 0A 08 01 06 00 41 00 11 00 00 0B', M);
  Check('call_indirect без таблиці відхилено', Err <> '');

  { Гарячий цикл рушія: точна ціна палива, злиті інструкції, швидкі шляхи пам'яті.
    Числа 44 і 1208 взято з першої (повільної) версії рушія: розбіжність означає,
    що оптимізація змінила облік палива або поведінку. }
  Err := Boot('01 06 01 60 01 7F 01 7F 03 02 01 00 07 05 01 01 66 00 00 0A 23 01 21 01 01 7F ' +
    '02 40 03 40 20 00 45 0D 01 20 01 20 00 6A 21 01 20 00 41 01 6B 21 00 0C 00 0B 0B 20 01 0B', 100000);
  Check('цикл: модуль створено', Err = '');
  Inst.Fuel := 100000;
  T := Run1('f', 100, R);
  Check('цикл: сума 1..100 = 5050', (T = wtNone) and (R = 5050));
  Inst.Fuel := 1208;
  T := Run1('f', 100, R);
  Check('цикл: на 100 ітерацій вистачає 1208 палива', (T = wtNone) and (R = 5050));
  Inst.Fuel := 1207;
  T := Run1('f', 100, R);
  Check('цикл: 1207 палива вже мало (облік точний)', T = wtFuel);
  Inst.Fuel := 44;
  T := Run1('f', 3, R);
  Check('цикл: 3 ітерації, рівно 44', (T = wtNone) and (R = 6));
  Inst.Fuel := 43;
  T := Run1('f', 3, R);
  Check('цикл: 3 ітерації, 43 мало', T = wtFuel);
  Err := Boot('01 06 01 60 01 7F 01 7F 03 02 01 00 07 05 01 01 66 00 00 0A 1D 01 1B 01 01 7F ' +
    '20 00 41 03 6C 41 E4 00 6A 20 00 73 20 00 41 FF 01 71 6B 21 01 20 01 0B', 1000);
  Inst.Fuel := 1000;
  T := Run1('f', 1000, R);
  Check('арифметика з багатобайтовими сталими: 3852', (Err = '') and (T = wtNone) and (R = 3852));
  Err := Boot('01 06 01 60 01 7F 01 7F 03 02 01 00 05 03 01 00 01 07 05 01 01 66 00 00 ' +
    '0A 13 01 11 00 41 08 20 00 36 02 00 41 08 28 02 00 41 01 6A 0B', 1000);
  Inst.Fuel := 1000;
  T := Run1('f', 41, R);
  Check('i32.store + i32.load: 41 -> 42', (Err = '') and (T = wtNone) and (R = 42));
  Err := Boot('01 06 01 60 01 7F 01 7F 03 02 01 00 05 03 01 00 01 07 05 01 01 66 00 00 ' +
    '0A 0D 01 0B 00 20 00 41 07 36 02 00 41 00 0B', 1000);
  Inst.Fuel := 1000;
  T := Run1('f', 65532, R);
  Check('i32.store в останні чотири байти пам''яті', (Err = '') and (T = wtNone));
  Inst.Fuel := 1000;
  T := Run1('f', 65533, R);
  Check('i32.store за межею пам''яті -> wtMemory', T = wtMemory);
  Inst.Fuel := 1000;
  T := Run1('f', $FFFFFFFF, R);
  Check('i32.store за адресою 2^32-1 -> wtMemory, не крах', T = wtMemory);

  WriteLn('Перевірок: ', Checks, '; помилок: ', Failures);
  if Failures <> 0 then
    Halt(1);
  WriteLn('VY_WASM_SELFTEST_OK');
end.
