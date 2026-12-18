{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  vy_wasm: руш╕й WebAssembly для ядра Вишн╕ (ADR 0016, ADR 0032, етап K4).

  Чиста лог╕ка: без SysUtils, без файл╕в, без мереж╕, без винятк╕в, щоб той самий код
  збирався ╕ на хост╕ (тести), ╕ п╕д x86_64-embedded в ядр╕. Ус╕ помилки це значення:
  Load ╕ Instantiate повертають текст причини ('' = добре), виконання поверта╓ TWasmTrap.

  Що вм╕╓ (св╕домо вузько, розширю╓ться, не ламаючись):
    * типи i32 та i64 (f32/f64 в╕дхиляються п╕д час завантаження з причиною);
    * call_indirect через таблицю 0 з перев╕ркою п╕дпису (wtSig при нев╕дпов╕дност╕);
    * керування: block, loop, if/else, br, br_if, br_table, return, call, unreachable;
    * зм╕нн╕: local.get/set/tee, global.get/set;
    * пам'ять: i32.load/store, load8_s/u, store8, memory.size/grow, сегменти даних;
    * арифметика, пор╕вняння, зсуви i32;
    * ╕мпорти функц╕й через Resolve: що хост не видав, модуль не отрима╓
      (так права з картки пакета стають можливостями, див. ADR 0016).

  Меж╕ безпеки: "паливо" на кожну ╕нструкц╕ю, л╕м╕т стор╕нок пам'ят╕, глибина виклик╕в,
  стек значень ╕ м╕ток ф╕ксованого розм╕ру, кожен доступ до пам'ят╕ перев╕ря╓ться.

  Чого v0 НЕ робить: повно╖ вал╕дац╕╖ тип╕в стеку за специф╕кац╕╓ю. Структуру (збалансован╕
  блоки, ╕ндекси м╕ток, локал╕в, функц╕й, глобал╕в, в╕дом╕ коди операц╕й) перев╕ря╓ Load;
  порушення тип╕в стеку п╕д час виконання ловить Exec (нестача чи переповнення стека це
  trap), але програма з хибною тип╕зац╕╓ю може дати н╕сен╕тний результат, не небезпеку для
  ядра: пам'ять ядра чужому коду недоступна.
}
{$mode objfpc}{$H+}
{$Q-}{$R-}
unit vy_wasm;

interface

const
  WasmPage = 65536;
  WasmStackMax = 4096;
  WasmLabelMax = 1024;
  WasmDepthMax = 200;
  WasmMaxParams = 8;
  WasmLocalsMax = 1024;
  WasmPagesCap = 256;            { стеля пам'ят╕ програми: 16 М╕Б }

type
  TWasmTrap = (wtNone, wtUnreachable, wtStack, wtDivZero, wtOverflow, wtMemory, wtFuel,
    wtDepth, wtHost, wtIndex, wtSig);

  TWasmFuncType = record
    NP: LongInt;
    P: array[0..WasmMaxParams - 1] of Byte;
    NR: LongInt;
    RT: Byte;                    { тип результату: $7F i32, $7E i64 }
  end;

  TWasmImport = record
    ModName, Name: string;
    TypeIdx: LongInt;
  end;

  TWasmExport = record
    Name: string;
    Kind: Byte;                  { 0 функц╕я, 2 пам'ять, 3 глобал }
    Idx: LongInt;
  end;

  TWasmBody = record
    Start, Stop, NLocals: LongInt;   { Start: перша ╕нструкц╕я; Stop: за останн╕м байтом }
  end;

  TWasmGlobal = record
    Mut: Boolean;
    Ty: Byte;
    Init: QWord;
  end;

  TWasmSeg = record
    Off, Pos, Len: LongInt;      { зсув у пам'ят╕, позиц╕я даних у модул╕, довжина }
  end;

  TWasmModule = record
    Data: AnsiString;
    Types: array of TWasmFuncType;
    Imports: array of TWasmImport;
    Funcs: array of LongInt;
    Bodies: array of TWasmBody;
    Globals: array of TWasmGlobal;
    Segs: array of TWasmSeg;
    HasTable: Boolean;
    Table: array of LongInt;     { номери функц╕й, -1 = порожньо }
    HasMem: Boolean;
    MemMin, MemMax: LongInt;     { MemMax = -1, якщо не задано }
    Exps: array of TWasmExport;
    StartFunc: LongInt;          { -1, якщо нема }
    JEnd, JElse: array of LongInt;
  end;

  { Поверта╓ номер хост-функц╕╖ (>= 0) або -1: модулю цей ╕мпорт не видано. }
  TWasmResolve = function(Ctx: Pointer; const ModName, Name: string): LongInt;
  { Виклик хост-функц╕╖. Inst вказу╓ на TWasmInst; хост бачить пам'ять через WasmMem*. }
  TWasmHostCall = function(Ctx: Pointer; Inst: Pointer; HostId: LongInt; Args: PQWord;
    NArgs: LongInt; out Res: QWord): TWasmTrap;

  TWasmLabel = record
    Kind: Byte;                  { 0 block, 1 loop, 2 т╕ло функц╕╖ }
    Cont, Height, Arity: LongInt;
  end;

  TWasmInst = record
    M: TWasmModule;
    Mem: array of Byte;
    Pages, MaxPages: LongInt;
    Globals: array of QWord;
    HostOf: array of LongInt;
    Stack: array[0..WasmStackMax - 1] of QWord;
    SP: LongInt;
    Labels: array[0..WasmLabelMax - 1] of TWasmLabel;
    LP: LongInt;
    Fuel: Int64;
    Depth: LongInt;
    Ctx: Pointer;
    HostCall: TWasmHostCall;
  end;
  PWasmInst = ^TWasmInst;

{ Розбира╓ й перев╕ря╓ структуру модуля. '' = добре. }
function WasmLoad(const Bytes: AnsiString; out M: TWasmModule): string;
{ Створю╓ екземпляр: резолвить ╕мпорти, вид╕ля╓ пам'ять, викону╓ start. '' = добре. }
function WasmInstantiate(const M: TWasmModule; var I: TWasmInst; Resolve: TWasmResolve;
  HostCall: TWasmHostCall; Ctx: Pointer; Fuel: Int64; MaxPages: LongInt): string;
{ Номер експортовано╖ функц╕╖ за ╕менем або -1. }
function WasmFindExport(const M: TWasmModule; const Name: string): LongInt;
{ Виклика╓ функц╕ю; Res ма╓ сенс, якщо HasRes. Паливо зада╓ I.Fuel до виклику. }
function WasmInvoke(var I: TWasmInst; Fn: LongInt; const Args: array of QWord;
  out Res: QWord; out HasRes: Boolean): TWasmTrap;
function WasmTrapText(T: TWasmTrap): string;

{ Доступ хоста до пам'ят╕ модуля (з перев╕ркою меж). }
function WasmMemRead(const I: TWasmInst; Addr, Len: LongInt; out Dest: AnsiString): Boolean;
function WasmMemWrite(var I: TWasmInst; Addr: LongInt; const Src: RawByteString): Boolean;

implementation

{$POINTERMATH ON}

function WasmTrapText(T: TWasmTrap): string;
begin
  case T of
    wtNone: Result := #$C2#$C5#$DA' '#$D0#$CF#$CD#$C9#$CC#$CF#$CB'';
    wtUnreachable: Result := #$C4#$CF#$D3#$D1#$C7#$CE#$D5#$D4#$CF' unreachable';
    wtStack: Result := #$D3#$D4#$C5#$CB': '#$CE#$C5#$D3#$D4#$C1#$DE#$C1' '#$C1#$C2#$CF' '#$D0#$C5#$D2#$C5#$D0#$CF#$D7#$CE#$C5#$CE#$CE#$D1'';
    wtDivZero: Result := #$C4#$A6#$CC#$C5#$CE#$CE#$D1' '#$CE#$C1' '#$CE#$D5#$CC#$D8'';
    wtOverflow: Result := #$D0#$C5#$D2#$C5#$D0#$CF#$D7#$CE#$C5#$CE#$CE#$D1' '#$C3#$A6#$CC#$CF#$C7#$CF'';
    wtMemory: Result := #$DA#$D7#$C5#$D2#$CE#$C5#$CE#$CE#$D1' '#$D0#$CF#$DA#$C1' '#$D0#$C1#$CD''''#$D1#$D4#$D4#$C0'';
    wtFuel: Result := #$D0#$C1#$CC#$C9#$D7#$CF' '#$D7#$C9#$DE#$C5#$D2#$D0#$C1#$CE#$CF'';
    wtDepth: Result := #$CE#$C1#$C4#$D4#$CF' '#$C7#$CC#$C9#$C2#$CF#$CB#$A6' '#$D7#$C9#$CB#$CC#$C9#$CB#$C9'';
    wtHost: Result := #$D7#$A6#$C4#$CD#$CF#$D7#$C1' '#$C8#$CF#$D3#$D4#$C1'';
    wtIndex: Result := #$C8#$C9#$C2#$CE#$C9#$CA' '#$A6#$CE#$C4#$C5#$CB#$D3'';
    wtSig: Result := #$D0#$A6#$C4#$D0#$C9#$D3' '#$D7#$C9#$CB#$CC#$C9#$CB#$D5' '#$CE#$C5' '#$DA#$C2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1'';
  end;
end;

function IntStr(V: LongInt): string;
begin
  Str(V, Result);
end;

{ ---------------------------------------------------------------- завантаження }

function WasmLoad(const Bytes: AnsiString; out M: TWasmModule): string;
var
  P, N: LongInt;
  Bad: string;
  NLoc: LongInt;

  function Fail(const Why: string): Boolean;
  begin
    if Bad = '' then
      Bad := Why + ' ('#$DA#$D3#$D5#$D7' ' + IntStr(P - 1) + ')';
    Result := True;
  end;

  function RdByte: Byte;
  begin
    Result := 0;
    if P > N then
    begin
      Fail(#$CF#$C2#$A6#$D2#$D7#$C1#$CE#$C9#$CA' '#$CD#$CF#$C4#$D5#$CC#$D8'');
      Exit;
    end;
    Result := Byte(Bytes[P]);
    Inc(P);
  end;

  function RdU32: LongWord;
  var
    Sh: LongInt;
    B: Byte;
    Acc: QWord;
  begin
    Result := 0;
    Acc := 0;
    Sh := 0;
    repeat
      B := RdByte;
      if Bad <> '' then
        Exit;
      if (Sh = 28) and ((B and $70) <> 0) then
      begin
        Fail('LEB128 u32 '#$DA#$C1#$D7#$C5#$CC#$C9#$CB#$C9#$CA'');
        Exit;
      end;
      Acc := Acc or (QWord(B and $7F) shl Sh);
      Inc(Sh, 7);
    until ((B and $80) = 0) or (Sh > 28);
    if (B and $80) <> 0 then
    begin
      Fail('LEB128 u32 '#$DA#$C1#$C4#$CF#$D7#$C7#$C9#$CA'');
      Exit;
    end;
    Result := LongWord(Acc);
  end;

  function RdS32: LongInt;
  var
    Sh: LongInt;
    B: Byte;
    Acc: Int64;
  begin
    Result := 0;
    Acc := 0;
    Sh := 0;
    repeat
      B := RdByte;
      if Bad <> '' then
        Exit;
      Acc := Acc or (Int64(B and $7F) shl Sh);
      Inc(Sh, 7);
    until ((B and $80) = 0) or (Sh >= 35);
    if (B and $80) <> 0 then
    begin
      Fail('LEB128 s32 '#$DA#$C1#$C4#$CF#$D7#$C7#$C9#$CA'');
      Exit;
    end;
    if (Sh < 64) and ((B and $40) <> 0) then
      Acc := Acc or (Int64(-1) shl Sh);
    if (Acc < -2147483648) or (Acc > 2147483647) then
    begin
      Fail('LEB128 s32 '#$D0#$CF#$DA#$C1' '#$CD#$C5#$D6#$C1#$CD#$C9'');
      Exit;
    end;
    Result := LongInt(Acc);
  end;

  function RdName: string;
  var
    L, K: LongWord;
  begin
    Result := '';
    L := RdU32;
    if Bad <> '' then
      Exit;
    if (L > 256) or (LongInt(L) > N - P + 1) then
    begin
      Fail(#$A6#$CD''''#$D1' '#$DA#$C1#$D7#$C5#$CC#$C9#$CB#$C5' '#$C1#$C2#$CF' '#$CF#$C2#$A6#$D2#$D7#$C1#$CE#$C5'');
      Exit;
    end;
    SetLength(Result, L);
    for K := 1 to L do
    begin
      Result[K] := Char(Bytes[P]);
      Inc(P);
    end;
  end;

  function RdS64: Int64;
  var
    Sh: LongInt;
    B: Byte;
    Acc: QWord;
  begin
    Result := 0;
    Acc := 0;
    Sh := 0;
    repeat
      B := RdByte;
      if Bad <> '' then
        Exit;
      if Sh < 64 then
        Acc := Acc or (QWord(B and $7F) shl Sh);
      Inc(Sh, 7);
    until ((B and $80) = 0) or (Sh >= 70);
    if (B and $80) <> 0 then
    begin
      Fail('LEB128 s64 '#$DA#$C1#$C4#$CF#$D7#$C7#$C9#$CA'');
      Exit;
    end;
    { У десят╕й груп╕ i64 лиша╓ться один значущий б╕т; решта мусить
      бути його знаковим розширенням. П╕дтриму╓мо padded LEB, але не
      дозволя╓мо обр╕зання зайвих б╕т╕в через зсув за межу QWord. }
    if (Sh = 70) and (B <> $00) and (B <> $7F) then
    begin
      Fail('LEB128 s64 '#$D0#$CF#$DA#$C1' '#$CD#$C5#$D6#$C1#$CD#$C9'');
      Exit;
    end;
    if (Sh < 64) and ((B and $40) <> 0) then
      Acc := Acc or (High(QWord) shl Sh);
    Result := Int64(Acc);
  end;

  { const-вираз: i32.const X end або i64.const X end }
  function RdInitExpr: QWord;
  var
    Op: Byte;
  begin
    Result := 0;
    Op := RdByte;
    if Op = $41 then
      Result := QWord(LongWord(RdS32))
    else if Op = $42 then
      Result := QWord(RdS64)
    else
    begin
      Fail(#$D0#$CF#$DE#$C1#$D4#$CB#$CF#$D7#$C5' '#$DA#$CE#$C1#$DE#$C5#$CE#$CE#$D1': '#$CC#$C9#$DB#$C5' i32.const '#$DE#$C9' i64.const');
      Exit;
    end;
    if RdByte <> $0B then
      Fail(#$D0#$CF#$DE#$C1#$D4#$CB#$CF#$D7#$C5' '#$DA#$CE#$C1#$DE#$C5#$CE#$CE#$D1' '#$C2#$C5#$DA' end');
  end;

  { поверта╓ код типу ($7F i32, $7E i64) або 0 при в╕дмов╕ }
  function ValType: Byte;
  var
    B: Byte;
  begin
    B := RdByte;
    Result := B;
    if (Bad = '') and (B <> $7F) and (B <> $7E) then
    begin
      Fail(#$D0#$A6#$C4#$D4#$D2#$C9#$CD#$D5#$C0#$D4#$D8#$D3#$D1' '#$CC#$C9#$DB#$C5' i32 '#$D4#$C1' i64 ('#$CB#$CF#$C4' '#$D4#$C9#$D0#$D5' ' + IntStr(B) + ')');
      Result := 0;
    end;
  end;

  procedure ScanBody(Idx: LongInt);
  type
    TOpen = record
      Pos, ElseAt: LongInt;
      IsIf: Boolean;
    end;
  var
    Stk: array[0..WasmLabelMax - 1] of TOpen;
    D, Op, Q, K, Cnt, Tot, NParams: LongInt;
    Body: TWasmBody;
    LAfter: LongWord;
    BT: Byte;
    FuncEnded: Boolean;
  begin
    FuncEnded := False;
    Body := M.Bodies[Idx];
    NParams := M.Types[M.Funcs[Idx]].NP;
    Tot := Length(M.Imports) + Length(M.Funcs);
    D := 0;
    P := Body.Start;
    while (P < Body.Stop) and (Bad = '') do
    begin
      Q := P;
      Op := RdByte;
      case Op of
        $00, $01, $0F, $1A, $1B: ;
        $02, $03, $04:
          begin
            BT := RdByte;
            if (BT <> $40) and (BT <> $7F) and (BT <> $7E) then
            begin
              Fail(#$D4#$C9#$D0' '#$C2#$CC#$CF#$CB#$C1': '#$CC#$C9#$DB#$C5' '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA', i32 '#$DE#$C9' i64');
              Break;
            end;
            if D >= WasmLabelMax then
            begin
              Fail(#$D7#$CB#$CC#$C1#$C4#$C5#$CE#$A6#$D3#$D4#$D8' '#$C2#$CC#$CF#$CB#$A6#$D7' '#$DA#$C1#$D7#$C5#$CC#$C9#$CB#$C1'');
              Break;
            end;
            Stk[D].Pos := Q;
            Stk[D].ElseAt := -1;
            Stk[D].IsIf := Op = $04;
            Inc(D);
          end;
        $05:
          begin
            if (D = 0) or (not Stk[D - 1].IsIf) or (Stk[D - 1].ElseAt >= 0) then
            begin
              Fail('else '#$C2#$C5#$DA' if');
              Break;
            end;
            Stk[D - 1].ElseAt := Q;
            M.JElse[Stk[D - 1].Pos] := Q;
          end;
        $0B:
          begin
            if D = 0 then
            begin
              if P <> Body.Stop then
                Fail(#$CB#$CF#$C4' '#$D0#$A6#$D3#$CC#$D1' '#$CB#$A6#$CE#$C3#$D1' '#$C6#$D5#$CE#$CB#$C3#$A6#$A7'');
              FuncEnded := True;
              Break;
            end;
            Dec(D);
            M.JEnd[Stk[D].Pos] := Q;
            if Stk[D].ElseAt >= 0 then
              M.JEnd[Stk[D].ElseAt] := Q;
          end;
        $0C, $0D:
          begin
            LAfter := RdU32;
            if (Bad = '') and (LongInt(LAfter) > D) then
              Fail('br: '#$CD#$A6#$D4#$CB#$C1' '#$D0#$CF#$DA#$C1' '#$D7#$CB#$CC#$C1#$C4#$C5#$CE#$A6#$D3#$D4#$C0'');
          end;
        $0E:
          begin
            Cnt := LongInt(RdU32);
            if (Bad = '') and ((Cnt < 0) or (Cnt > 1024)) then
              Fail('br_table '#$DA#$C1#$D7#$C5#$CC#$C9#$CB#$C9#$CA'');
            K := 0;
            while (Bad = '') and (K <= Cnt) do
            begin
              LAfter := RdU32;
              if (Bad = '') and (LongInt(LAfter) > D) then
                Fail('br_table: '#$CD#$A6#$D4#$CB#$C1' '#$D0#$CF#$DA#$C1' '#$D7#$CB#$CC#$C1#$C4#$C5#$CE#$A6#$D3#$D4#$C0'');
              Inc(K);
            end;
          end;
        $10:
          begin
            LAfter := RdU32;
            if (Bad = '') and (LongInt(LAfter) >= Tot) then
              Fail('call: '#$C6#$D5#$CE#$CB#$C3#$A6#$A7' '#$CE#$C5#$CD#$C1'');
          end;
        $20, $21, $22:
          begin
            LAfter := RdU32;
            if (Bad = '') and (LongInt(LAfter) >= NParams + Body.NLocals) then
              Fail(#$CC#$CF#$CB#$C1#$CC#$D8#$CE#$CF#$A7' '#$DA#$CD#$A6#$CE#$CE#$CF#$A7' '#$CE#$C5#$CD#$C1'');
          end;
        $23, $24:
          begin
            LAfter := RdU32;
            if (Bad = '') and (LongInt(LAfter) >= Length(M.Globals)) then
              Fail(#$C7#$CC#$CF#$C2#$C1#$CC#$C1' '#$CE#$C5#$CD#$C1'');
          end;
        $11:
          begin
            LAfter := RdU32;
            if (Bad = '') and (LongInt(LAfter) >= Length(M.Types)) then
              Fail('call_indirect: '#$D4#$C9#$D0#$D5' '#$CE#$C5#$CD#$C1'');
            if (Bad = '') and (RdByte <> 0) then
              Fail('call_indirect: '#$CC#$C9#$DB#$C5' '#$D4#$C1#$C2#$CC#$C9#$C3#$D1' 0');
            if (Bad = '') and not M.HasTable then
              Fail('call_indirect '#$C2#$C5#$DA' '#$D4#$C1#$C2#$CC#$C9#$C3#$A6'');
          end;
        $28, $29, $2C..$35, $36, $37, $3A..$3E:
          begin
            RdU32;
            RdU32;
            if (Bad = '') and not M.HasMem then
              Fail(#$C4#$CF#$D3#$D4#$D5#$D0' '#$C4#$CF' '#$D0#$C1#$CD''''#$D1#$D4#$A6' '#$C2#$C5#$DA' '#$D0#$C1#$CD''''#$D1#$D4#$A6'');
          end;
        $3F, $40:
          begin
            if RdByte <> 0 then
              Fail(#$DA#$C1#$D2#$C5#$DA#$C5#$D2#$D7#$CF#$D7#$C1#$CE#$C9#$CA' '#$C2#$C1#$CA#$D4' memory.size/grow');
            if (Bad = '') and not M.HasMem then
              Fail('memory.* '#$C2#$C5#$DA' '#$D0#$C1#$CD''''#$D1#$D4#$A6'');
          end;
        $41: RdS32;
        $42: RdS64;
        $45..$5A, $67..$8A, $A7, $AC, $AD, $C0..$C4: ;
      else
        Fail(#$CE#$C5#$D0#$A6#$C4#$D4#$D2#$C9#$CD#$D5#$D7#$C1#$CE#$C1' '#$CF#$D0#$C5#$D2#$C1#$C3#$A6#$D1' 0x' + IntStr(Op));
      end;
    end;
    if (Bad = '') and (D <> 0) then
      Fail(#$CE#$C5#$DA#$C1#$CB#$D2#$C9#$D4#$C9#$CA' '#$C2#$CC#$CF#$CB' '#$D5' '#$D4#$A6#$CC#$A6' '#$C6#$D5#$CE#$CB#$C3#$A6#$A7'');
    if (Bad = '') and (Body.Stop <= Body.Start) then
      Fail(#$D0#$CF#$D2#$CF#$D6#$CE#$A4' '#$D4#$A6#$CC#$CF' '#$C6#$D5#$CE#$CB#$C3#$A6#$A7'');
    if (Bad = '') and not FuncEnded then
      Fail(#$D4#$A6#$CC#$CF' '#$C6#$D5#$CE#$CB#$C3#$A6#$A7' '#$C2#$C5#$DA' end');
  end;

var
  SecId: Byte;
  SecEnd, K, J, Cnt, Count, T0: LongInt;
  Sz: LongWord;
  Kind: Byte;
  Fl: LongWord;
  Seen: set of Byte;
begin
  Result := '';
  Bad := '';
  N := Length(Bytes);
  P := 1;
  M.Data := Bytes;
  SetLength(M.Types, 0);
  SetLength(M.Imports, 0);
  SetLength(M.Funcs, 0);
  SetLength(M.Bodies, 0);
  SetLength(M.Globals, 0);
  SetLength(M.Segs, 0);
  SetLength(M.Exps, 0);
  M.HasMem := False;
  M.HasTable := False;
  SetLength(M.Table, 0);
  M.MemMin := 0;
  M.MemMax := -1;
  M.StartFunc := -1;
  SetLength(M.JEnd, N + 2);
  SetLength(M.JElse, N + 2);
  for K := 0 to N + 1 do
  begin
    M.JEnd[K] := -1;
    M.JElse[K] := -1;
  end;
  if (N < 8) or (Copy(Bytes, 1, 8) <> #0'asm'#1#0#0#0) then
    Exit(#$CE#$C5' '#$CD#$CF#$C4#$D5#$CC#$D8' WebAssembly 1.0 ('#$CD#$C1#$C7#$A6#$D1' '#$DE#$C9' '#$D7#$C5#$D2#$D3#$A6#$D1')');
  P := 9;
  Seen := [];
  while (P <= N) and (Bad = '') do
  begin
    SecId := RdByte;
    Sz := RdU32;
    if Bad <> '' then
      Break;
    { Sz ма╓ тип u32; перев╕ря╓мо межу без знакового звуження. }
    if QWord(Sz) > QWord(N - P + 1) then
    begin
      Fail(#$D3#$C5#$CB#$C3#$A6#$D1' '#$D7#$C9#$C8#$CF#$C4#$C9#$D4#$D8' '#$DA#$C1' '#$CD#$C5#$D6#$A6' '#$CD#$CF#$C4#$D5#$CC#$D1'');
      Break;
    end;
    SecEnd := P + LongInt(Sz);
    if SecId <> 0 then
    begin
      if SecId in Seen then
      begin
        Fail(#$D3#$C5#$CB#$C3#$A6#$D1' '#$D0#$CF#$D7#$D4#$CF#$D2#$C5#$CE#$C1'');
        Break;
      end;
      Include(Seen, SecId);
    end;
    case SecId of
      0: P := SecEnd;
      1:
        begin
          Count := LongInt(RdU32);
          if (Count < 0) or (Count > 1024) then
            Fail(#$D4#$C9#$D0#$A6#$D7' '#$DA#$C1#$D7#$C5#$CC#$C9#$CB#$C1' '#$CB#$A6#$CC#$D8#$CB#$A6#$D3#$D4#$D8'');
          SetLength(M.Types, Count);
          for K := 0 to Count - 1 do
          begin
            if Bad <> '' then
              Break;
            if RdByte <> $60 then
            begin
              Fail(#$D4#$C9#$D0' '#$C6#$D5#$CE#$CB#$C3#$A6#$A7' '#$CD#$C1#$A4' '#$D0#$CF#$DE#$C9#$CE#$C1#$D4#$C9#$D3#$D8' '#$DA' 0x60');
              Break;
            end;
            M.Types[K].NP := LongInt(RdU32);
            if (Bad = '') and ((M.Types[K].NP < 0) or (M.Types[K].NP > WasmMaxParams)) then
              Fail(#$D0#$C1#$D2#$C1#$CD#$C5#$D4#$D2#$A6#$D7' '#$DA#$C1#$C2#$C1#$C7#$C1#$D4#$CF'');
            for J := 0 to M.Types[K].NP - 1 do
              if Bad = '' then
              M.Types[K].P[J] := ValType;
            M.Types[K].NR := LongInt(RdU32);
            if (Bad = '') and (M.Types[K].NR > 1) then
              Fail('v0: '#$CE#$C5' '#$C2#$A6#$CC#$D8#$DB#$C5' '#$CF#$C4#$CE#$CF#$C7#$CF' '#$D2#$C5#$DA#$D5#$CC#$D8#$D4#$C1#$D4#$D5'');
            M.Types[K].RT := 0;
            for J := 0 to M.Types[K].NR - 1 do
              if Bad = '' then
                M.Types[K].RT := ValType;
          end;
        end;
      2:
        begin
          Count := LongInt(RdU32);
          if (Count < 0) or (Count > 256) then
            Fail(#$A6#$CD#$D0#$CF#$D2#$D4#$A6#$D7' '#$DA#$C1#$D7#$C5#$CC#$C9#$CB#$C1' '#$CB#$A6#$CC#$D8#$CB#$A6#$D3#$D4#$D8'');
          SetLength(M.Imports, Count);
          for K := 0 to Count - 1 do
          begin
            if Bad <> '' then
              Break;
            M.Imports[K].ModName := RdName;
            M.Imports[K].Name := RdName;
            Kind := RdByte;
            if (Bad = '') and (Kind <> 0) then
            begin
              Fail('v0 '#$A6#$CD#$D0#$CF#$D2#$D4#$D5#$A4' '#$CC#$C9#$DB#$C5' '#$C6#$D5#$CE#$CB#$C3#$A6#$A7'');
              Break;
            end;
            M.Imports[K].TypeIdx := LongInt(RdU32);
            if (Bad = '') and ((M.Imports[K].TypeIdx < 0) or (M.Imports[K].TypeIdx >= Length(M.Types))) then
              Fail(#$A6#$CD#$D0#$CF#$D2#$D4': '#$C8#$C9#$C2#$CE#$C9#$CA' '#$D4#$C9#$D0'');
          end;
        end;
      3:
        begin
          Count := LongInt(RdU32);
          if (Count < 0) or (Count > 4096) then
            Fail(#$C6#$D5#$CE#$CB#$C3#$A6#$CA' '#$DA#$C1#$D7#$C5#$CC#$C9#$CB#$C1' '#$CB#$A6#$CC#$D8#$CB#$A6#$D3#$D4#$D8'');
          SetLength(M.Funcs, Count);
          for K := 0 to Count - 1 do
          begin
            if Bad <> '' then
              Break;
            M.Funcs[K] := LongInt(RdU32);
            if (Bad = '') and ((M.Funcs[K] < 0) or (M.Funcs[K] >= Length(M.Types))) then
              Fail(#$C6#$D5#$CE#$CB#$C3#$A6#$D1': '#$C8#$C9#$C2#$CE#$C9#$CA' '#$D4#$C9#$D0'');
          end;
        end;
      4:
        begin
          Count := LongInt(RdU32);
          if (Bad = '') and (Count <> 1) then
            Fail('v0: '#$D2#$A6#$D7#$CE#$CF' '#$CF#$C4#$CE#$C1' '#$D4#$C1#$C2#$CC#$C9#$C3#$D1'');
          if (Bad = '') and (RdByte <> $70) then
            Fail(#$D4#$C1#$C2#$CC#$C9#$C3#$D1': '#$CC#$C9#$DB#$C5' funcref');
          Fl := RdU32;
          T0 := LongInt(RdU32);
          if (Bad = '') and (Fl = 1) then
            RdU32
          else if (Bad = '') and (Fl <> 0) then
            Fail(#$CD#$C5#$D6#$A6' '#$D4#$C1#$C2#$CC#$C9#$C3#$A6': '#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C9#$CA' '#$D0#$D2#$C1#$D0#$CF#$D2'');
          if (Bad = '') and ((T0 < 0) or (T0 > 65536)) then
            Fail(#$D4#$C1#$C2#$CC#$C9#$C3#$D1' '#$DA#$C1#$D7#$C5#$CC#$C9#$CB#$C1'');
          if Bad = '' then
          begin
            M.HasTable := True;
            SetLength(M.Table, T0);
            for K := 0 to T0 - 1 do
              M.Table[K] := -1;
          end;
        end;
      9:
        begin
          Count := LongInt(RdU32);
          if (Count < 0) or (Count > 1024) then
            Fail(#$C5#$CC#$C5#$CD#$C5#$CE#$D4#$A6#$D7' '#$DA#$C1#$D7#$C5#$CC#$C9#$CB#$C1' '#$CB#$A6#$CC#$D8#$CB#$A6#$D3#$D4#$D8'');
          for K := 0 to Count - 1 do
          begin
            if Bad <> '' then
              Break;
            if RdU32 <> 0 then
            begin
              Fail('v0: '#$CC#$C9#$DB#$C5' '#$C1#$CB#$D4#$C9#$D7#$CE#$A6' '#$C5#$CC#$C5#$CD#$C5#$CE#$D4#$C9' '#$D4#$C1#$C2#$CC#$C9#$C3#$A6' 0');
              Break;
            end;
            T0 := LongInt(LongWord(RdInitExpr));
            Cnt := LongInt(RdU32);
            if (Bad = '') and (not M.HasTable or (T0 < 0) or (Cnt < 0) or (Int64(T0) + Cnt > Length(M.Table))) then
            begin
              Fail(#$C5#$CC#$C5#$CD#$C5#$CE#$D4' '#$D7#$C9#$C8#$CF#$C4#$C9#$D4#$D8' '#$DA#$C1' '#$D4#$C1#$C2#$CC#$C9#$C3#$C0'');
              Break;
            end;
            for J := 0 to Cnt - 1 do
              if Bad = '' then
                M.Table[T0 + J] := LongInt(RdU32);
          end;
        end;
      5:
        begin
          Count := LongInt(RdU32);
          if (Bad = '') and (Count <> 1) then
            Fail('v0: '#$D2#$A6#$D7#$CE#$CF' '#$CF#$C4#$CE#$C1' '#$D0#$C1#$CD''''#$D1#$D4#$D8'');
          Fl := RdU32;
          M.MemMin := LongInt(RdU32);
          M.HasMem := True;
          if (Bad = '') and (Fl = 1) then
            M.MemMax := LongInt(RdU32)
          else if (Bad = '') and (Fl <> 0) then
            Fail(#$CD#$C5#$D6#$A6' '#$D0#$C1#$CD''''#$D1#$D4#$A6': '#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C9#$CA' '#$D0#$D2#$C1#$D0#$CF#$D2'');
          if (Bad = '') and ((M.MemMin < 0) or (M.MemMin > WasmPagesCap)) then
            Fail(#$D0#$C1#$CD''''#$D1#$D4#$A6' '#$DA#$C1#$C2#$C1#$C7#$C1#$D4#$CF' '#$D3#$D4#$CF#$D2#$A6#$CE#$CF#$CB'');
        end;
      6:
        begin
          Count := LongInt(RdU32);
          if (Count < 0) or (Count > 256) then
            Fail(#$C7#$CC#$CF#$C2#$C1#$CC#$A6#$D7' '#$DA#$C1#$D7#$C5#$CC#$C9#$CB#$C1' '#$CB#$A6#$CC#$D8#$CB#$A6#$D3#$D4#$D8'');
          SetLength(M.Globals, Count);
          for K := 0 to Count - 1 do
          begin
            if Bad <> '' then
              Break;
            M.Globals[K].Ty := ValType;
            M.Globals[K].Mut := RdByte = 1;
            M.Globals[K].Init := RdInitExpr;
          end;
        end;
      7:
        begin
          Count := LongInt(RdU32);
          if (Count < 0) or (Count > 1024) then
            Fail(#$C5#$CB#$D3#$D0#$CF#$D2#$D4#$A6#$D7' '#$DA#$C1#$D7#$C5#$CC#$C9#$CB#$C1' '#$CB#$A6#$CC#$D8#$CB#$A6#$D3#$D4#$D8'');
          SetLength(M.Exps, Count);
          for K := 0 to Count - 1 do
          begin
            if Bad <> '' then
              Break;
            M.Exps[K].Name := RdName;
            M.Exps[K].Kind := RdByte;
            M.Exps[K].Idx := LongInt(RdU32);
          end;
        end;
      8:
        begin
          M.StartFunc := LongInt(RdU32);
        end;
      10:
        begin
          Count := LongInt(RdU32);
          if (Bad = '') and (Count <> Length(M.Funcs)) then
            Fail(#$CB#$CF#$C4#$CF#$D7#$C9#$C8' '#$D4#$A6#$CC' '#$CE#$C5' '#$D3#$D4#$A6#$CC#$D8#$CB#$C9', '#$D3#$CB#$A6#$CC#$D8#$CB#$C9' '#$C6#$D5#$CE#$CB#$C3#$A6#$CA'');
          SetLength(M.Bodies, Count);
          for K := 0 to Count - 1 do
          begin
            if Bad <> '' then
              Break;
            Sz := RdU32;
            if (Bad = '') and (P > SecEnd) then
            begin
              Fail(#$D4#$A6#$CC#$CF' '#$C6#$D5#$CE#$CB#$C3#$A6#$A7' '#$D7#$C9#$C8#$CF#$C4#$C9#$D4#$D8' '#$DA#$C1' '#$D3#$C5#$CB#$C3#$A6#$C0'');
              Break;
            end;
            if (Bad = '') and (QWord(Sz) > QWord(SecEnd - P)) then
            begin
              Fail(#$D4#$A6#$CC#$CF' '#$C6#$D5#$CE#$CB#$C3#$A6#$A7' '#$D7#$C9#$C8#$CF#$C4#$C9#$D4#$D8' '#$DA#$C1' '#$D3#$C5#$CB#$C3#$A6#$C0'');
              Break;
            end;
            T0 := P + LongInt(Sz);
            Cnt := LongInt(RdU32);
            NLoc := 0;
            for J := 1 to Cnt do
            begin
              if Bad <> '' then
                Break;
              Fl := RdU32;
              ValType;
              NLoc := NLoc + LongInt(Fl);
              if (Bad = '') and ((NLoc < 0) or (NLoc > WasmLocalsMax)) then
                Fail(#$CC#$CF#$CB#$C1#$CC#$D8#$CE#$C9#$C8' '#$DA#$CD#$A6#$CE#$CE#$C9#$C8' '#$DA#$C1#$C2#$C1#$C7#$C1#$D4#$CF'');
            end;
            M.Bodies[K].Start := P;
            M.Bodies[K].Stop := T0;
            M.Bodies[K].NLocals := NLoc;
            if (Bad = '') and (T0 <= P) then
              Fail(#$D0#$CF#$D2#$CF#$D6#$CE#$A4' '#$D4#$A6#$CC#$CF' '#$C6#$D5#$CE#$CB#$C3#$A6#$A7'');
            P := T0;
          end;
        end;
      11:
        begin
          Count := LongInt(RdU32);
          if (Count < 0) or (Count > 1024) then
            Fail(#$D3#$C5#$C7#$CD#$C5#$CE#$D4#$A6#$D7' '#$C4#$C1#$CE#$C9#$C8' '#$DA#$C1#$D7#$C5#$CC#$C9#$CB#$C1' '#$CB#$A6#$CC#$D8#$CB#$A6#$D3#$D4#$D8'');
          SetLength(M.Segs, Count);
          for K := 0 to Count - 1 do
          begin
            if Bad <> '' then
              Break;
            if RdU32 <> 0 then
            begin
              Fail('v0: '#$CC#$C9#$DB#$C5' '#$C1#$CB#$D4#$C9#$D7#$CE#$A6' '#$D3#$C5#$C7#$CD#$C5#$CE#$D4#$C9' '#$D0#$C1#$CD''''#$D1#$D4#$A6' 0');
              Break;
            end;
            M.Segs[K].Off := LongInt(LongWord(RdInitExpr));
            M.Segs[K].Len := LongInt(RdU32);
            M.Segs[K].Pos := P;
            if (Bad = '') and ((M.Segs[K].Len < 0) or (M.Segs[K].Len > SecEnd - P) or (M.Segs[K].Off < 0)) then
              Fail(#$D3#$C5#$C7#$CD#$C5#$CE#$D4' '#$C4#$C1#$CE#$C9#$C8' '#$D7#$C9#$C8#$CF#$C4#$C9#$D4#$D8' '#$DA#$C1' '#$CD#$C5#$D6#$A6'');
            P := P + M.Segs[K].Len;
          end;
        end;
    else
      Fail(#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C1' '#$D3#$C5#$CB#$C3#$A6#$D1' ' + IntStr(SecId));
    end;
    if (Bad = '') and (P <> SecEnd) then
      Fail(#$D3#$C5#$CB#$C3#$A6#$D1' ' + IntStr(SecId) + ': '#$D2#$CF#$DA#$CD#$A6#$D2' '#$CE#$C5' '#$DA#$C2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1' '#$DA' '#$D7#$CD#$A6#$D3#$D4#$CF#$CD'');
  end;
  if Bad = '' then
  begin
    if Length(M.Bodies) <> Length(M.Funcs) then
      Fail(#$CE#$C5#$CD#$C1#$A4' '#$D3#$C5#$CB#$C3#$A6#$A7' '#$CB#$CF#$C4#$D5'');
  end;
  if Bad = '' then
    for K := 0 to High(M.Bodies) do
      if Bad = '' then
        ScanBody(K);
  if (Bad = '') and (M.StartFunc >= Length(M.Imports) + Length(M.Funcs)) then
    Fail('start: '#$C6#$D5#$CE#$CB#$C3#$A6#$A7' '#$CE#$C5#$CD#$C1'');
  if Bad = '' then
    for K := 0 to High(M.Table) do
      if (M.Table[K] >= Length(M.Imports) + Length(M.Funcs)) then
        Fail(#$C5#$CC#$C5#$CD#$C5#$CE#$D4' '#$D4#$C1#$C2#$CC#$C9#$C3#$A6': '#$C6#$D5#$CE#$CB#$C3#$A6#$A7' '#$CE#$C5#$CD#$C1'');
  if Bad = '' then
    for K := 0 to High(M.Exps) do
      if (M.Exps[K].Kind = 0) and (M.Exps[K].Idx >= Length(M.Imports) + Length(M.Funcs)) then
        Fail(#$C5#$CB#$D3#$D0#$CF#$D2#$D4': '#$C6#$D5#$CE#$CB#$C3#$A6#$A7' '#$CE#$C5#$CD#$C1'');
  Result := Bad;
end;

function WasmFindExport(const M: TWasmModule; const Name: string): LongInt;
var
  K: LongInt;
begin
  Result := -1;
  for K := 0 to High(M.Exps) do
    if (M.Exps[K].Kind = 0) and (M.Exps[K].Name = Name) then
      Exit(M.Exps[K].Idx);
end;

{ ---------------------------------------------------------------- пам'ять хоста }

function WasmMemRead(const I: TWasmInst; Addr, Len: LongInt; out Dest: AnsiString): Boolean;
var
  K: LongInt;
begin
  Dest := '';
  if (Addr < 0) or (Len < 0) or (Int64(Addr) + Len > Length(I.Mem)) then
    Exit(False);
  SetLength(Dest, Len);
  for K := 0 to Len - 1 do
    Dest[K + 1] := Char(I.Mem[Addr + K]);
  Result := True;
end;

function WasmMemWrite(var I: TWasmInst; Addr: LongInt; const Src: RawByteString): Boolean;
var
  K: LongInt;
begin
  if (Addr < 0) or (Int64(Addr) + Length(Src) > Length(I.Mem)) then
    Exit(False);
  for K := 1 to Length(Src) do
    I.Mem[Addr + K - 1] := Byte(Src[K]);
  Result := True;
end;

{ ---------------------------------------------------------------- виконання }

{ Значення на стеку 64-б╕тн╕. i32 лежить розширений нулями (старш╕ 32 б╕ти завжди 0). }

function SExt(V: QWord; Bits: LongInt): QWord;
begin
  if Bits >= 64 then
    Exit(V);
  if ((V shr (Bits - 1)) and 1) <> 0 then
    Result := V or (High(QWord) shl Bits)
  else
    Result := V and ((QWord(1) shl Bits) - 1);
end;

function Sar64(V: QWord; N: LongInt): QWord;
begin
  if N = 0 then
    Exit(V);
  Result := V shr N;
  if V >= QWord($8000000000000000) then
    Result := Result or (High(QWord) shl (64 - N));
end;

function Sgn(A: QWord; Wide: Boolean): Int64;
begin
  if Wide then
    Result := Int64(A)
  else
    Result := Int64(LongInt(LongWord(A)));
end;

{ K: 0 eq, 1 ne, 2 lt_s, 3 lt_u, 4 gt_s, 5 gt_u, 6 le_s, 7 le_u, 8 ge_s, 9 ge_u }
function CmpOp(K: LongInt; A, B: QWord; Wide: Boolean): QWord;
var
  SA, SB: Int64;
  R: Boolean;
begin
  if not Wide then
  begin
    A := A and $FFFFFFFF;
    B := B and $FFFFFFFF;
  end;
  SA := Sgn(A, Wide);
  SB := Sgn(B, Wide);
  case K of
    0: R := A = B;
    1: R := A <> B;
    2: R := SA < SB;
    3: R := A < B;
    4: R := SA > SB;
    5: R := A > B;
    6: R := SA <= SB;
    7: R := A <= B;
    8: R := SA >= SB;
  else
    R := A >= B;
  end;
  if R then
    Result := 1
  else
    Result := 0;
end;

{ K: 0 add, 1 sub, 2 mul, 3 div_s, 4 div_u, 5 rem_s, 6 rem_u, 7 and, 8 or, 9 xor,
  10 shl, 11 shr_s, 12 shr_u, 13 rotl, 14 rotr }
function BinOp(K: LongInt; A, B: QWord; Wide: Boolean; out R: QWord): TWasmTrap;
var
  Mask: QWord;
  Bits, N: LongInt;
  SA, SB, MinS: Int64;
begin
  Result := wtNone;
  R := 0;
  if Wide then
  begin
    Mask := High(QWord);
    Bits := 64;
    MinS := Low(Int64);
  end
  else
  begin
    Mask := $FFFFFFFF;
    Bits := 32;
    MinS := -2147483648;
  end;
  A := A and Mask;
  B := B and Mask;
  SA := Sgn(A, Wide);
  SB := Sgn(B, Wide);
  N := LongInt(B and QWord(Bits - 1));
  case K of
    0: R := (A + B) and Mask;
    1: R := (A - B) and Mask;
    2: R := (A * B) and Mask;
    3:
      if SB = 0 then
        Result := wtDivZero
      else if (SA = MinS) and (SB = -1) then
        Result := wtOverflow
      else
        R := QWord(SA div SB) and Mask;
    4:
      if B = 0 then
        Result := wtDivZero
      else
        R := A div B;
    5:
      if SB = 0 then
        Result := wtDivZero
      else if SB = -1 then
        R := 0
      else
        R := QWord(SA mod SB) and Mask;
    6:
      if B = 0 then
        Result := wtDivZero
      else
        R := A mod B;
    7: R := A and B;
    8: R := A or B;
    9: R := A xor B;
    10: R := (A shl N) and Mask;
    11: R := Sar64(QWord(SA), N) and Mask;
    12: R := A shr N;
    13:
      if N = 0 then
        R := A
      else
        R := ((A shl N) or (A shr (Bits - N))) and Mask;
    14:
      if N = 0 then
        R := A
      else
        R := ((A shr N) or (A shl (Bits - N))) and Mask;
  end;
end;

{ K: 0 clz, 1 ctz, 2 popcnt }
function UnOp(K: LongInt; A: QWord; Wide: Boolean): QWord;
var
  Bits, N, C: LongInt;
begin
  if Wide then
    Bits := 64
  else
  begin
    Bits := 32;
    A := A and $FFFFFFFF;
  end;
  C := 0;
  case K of
    0:
      begin
        for N := Bits - 1 downto 0 do
          if ((A shr N) and 1) = 0 then
            Inc(C)
          else
            Break;
      end;
    1:
      begin
        for N := 0 to Bits - 1 do
          if ((A shr N) and 1) = 0 then
            Inc(C)
          else
            Break;
      end;
  else
    for N := 0 to Bits - 1 do
      if ((A shr N) and 1) <> 0 then
        Inc(C);
  end;
  Result := QWord(C);
end;

function FuncTy(const M: TWasmModule; Fn: LongInt): TWasmFuncType;
begin
  if Fn < Length(M.Imports) then
    Result := M.Types[M.Imports[Fn].TypeIdx]
  else
    Result := M.Types[M.Funcs[Fn - Length(M.Imports)]];
end;

function SameSig(const A, B: TWasmFuncType): Boolean;
var
  K: LongInt;
begin
  Result := (A.NP = B.NP) and (A.NR = B.NR) and ((A.NR = 0) or (A.RT = B.RT));
  if Result then
    for K := 0 to A.NP - 1 do
      if A.P[K] <> B.P[K] then
        Exit(False);
end;

function Exec(var I: TWasmInst; Fn: LongInt): TWasmTrap;
var
  T: TWasmTrap;
  Pc, Base, LBase, NImp, OpBase, OpPos: LongInt;
  Body: TWasmBody;
  Ty: TWasmFuncType;
  Op, BT: Byte;
  Done: Boolean;
  A, B, V64, Q: QWord;
  X: LongWord;
  Addr, K, N, Cnt, Tgt, Sz: LongInt;
  HostRes: QWord;
  { Код модуля як масив з 1-базовою адресац╕╓ю (як AnsiString), без звернень до рядка. }
  Code: PByte;
  { Гарячий цикл трима╓ л╕чильник, вершину стека й паливо у локальних зм╕нних, як╕
    не захоплюють вкладен╕ процедури, тож лишаються в рег╕страх. Перед пов╕льним
    шляхом ╖х записують у Pc, I.SP, I.Fuel ╕ зчитують назад. }
  P, S, Tg2: LongInt;
  Fl: Int64;
  Stk: PQWord;
  Hot: Boolean;

  function Pop: QWord;
  begin
    if I.SP <= OpBase then
    begin
      T := wtStack;
      Exit(0);
    end;
    Dec(I.SP);
    Result := I.Stack[I.SP];
  end;

  procedure Push(V: QWord);
  begin
    if I.SP >= WasmStackMax then
    begin
      T := wtStack;
      Exit;
    end;
    I.Stack[I.SP] := V;
    Inc(I.SP);
  end;

  function U32: LongWord;
  var
    Sh: LongInt;
    Bt: Byte;
  begin
    Bt := Code[Pc];
    Inc(Pc);
    if Bt < $80 then
      Exit(Bt);
    Result := Bt and $7F;
    Sh := 7;
    repeat
      Bt := Code[Pc];
      Inc(Pc);
      Result := Result or (LongWord(Bt and $7F) shl Sh);
      Inc(Sh, 7);
    until ((Bt and $80) = 0) or (Sh > 28);
  end;

  function S32: LongInt;
  var
    Sh: LongInt;
    Bt: Byte;
    Acc: Int64;
  begin
    Acc := 0;
    Sh := 0;
    repeat
      Bt := Code[Pc];
      Inc(Pc);
      Acc := Acc or (Int64(Bt and $7F) shl Sh);
      Inc(Sh, 7);
    until ((Bt and $80) = 0) or (Sh >= 35);
    if (Sh < 64) and ((Bt and $40) <> 0) then
      Acc := Acc or (Int64(-1) shl Sh);
    Result := LongInt(Acc);
  end;

  function S64: QWord;
  var
    Sh: LongInt;
    Bt: Byte;
    Acc: QWord;
  begin
    Acc := 0;
    Sh := 0;
    repeat
      Bt := Code[Pc];
      Inc(Pc);
      if Sh < 64 then
        Acc := Acc or (QWord(Bt and $7F) shl Sh);
      Inc(Sh, 7);
    until ((Bt and $80) = 0) or (Sh >= 70);
    if (Sh < 64) and ((Bt and $40) <> 0) then
      Acc := Acc or (High(QWord) shl Sh);
    Result := Acc;
  end;

  procedure Finish;
  var
    R: QWord;
  begin
    R := 0;
    if Ty.NR = 1 then
    begin
      R := Pop;
      if T <> wtNone then
        Exit;
    end;
    I.SP := Base;
    if Ty.NR = 1 then
    begin
      OpBase := 0;
      Push(R);
    end;
    I.LP := LBase;
    Dec(I.Depth);
    Done := True;
  end;

  procedure Branch(Nn: LongInt);
  var
    Tg, Ar, H, Kk: LongInt;
  begin
    Tg := I.LP - 1 - Nn;
    if (Tg < LBase) or (Tg >= I.LP) then
    begin
      T := wtIndex;
      Exit;
    end;
    if Tg = LBase then
    begin
      Finish;
      Exit;
    end;
    Ar := I.Labels[Tg].Arity;
    H := I.Labels[Tg].Height;
    if I.SP - Ar < H then
    begin
      T := wtStack;
      Exit;
    end;
    for Kk := 0 to Ar - 1 do
      I.Stack[H + Kk] := I.Stack[I.SP - Ar + Kk];
    I.SP := H + Ar;
    Pc := I.Labels[Tg].Cont;
    if I.Labels[Tg].Kind = 1 then
      I.LP := Tg + 1
    else
      I.LP := Tg;
  end;

  procedure PushLabel(Kind: Byte; Cont, Arity: LongInt);
  begin
    if I.LP >= WasmLabelMax then
    begin
      T := wtStack;
      Exit;
    end;
    I.Labels[I.LP].Kind := Kind;
    I.Labels[I.LP].Cont := Cont;
    I.Labels[I.LP].Height := I.SP;
    I.Labels[I.LP].Arity := Arity;
    Inc(I.LP);
  end;

  { align+offset; для запису спершу зн╕ма╓ значення, дал╕ адресу; поверта╓ перев╕рену адресу }
  function MemAddr(Size: LongInt; IsStore: Boolean; out Val: QWord): LongInt;
  var
    Off: LongWord;
    Ad: Int64;
  begin
    U32;
    Off := U32;
    Val := 0;
    if IsStore then
      Val := Pop;
    Ad := Int64(Pop and $FFFFFFFF) + Int64(Off);
    if (T = wtNone) and (Ad + Size > Length(I.Mem)) then
      T := wtMemory;
    if T <> wtNone then
      Result := 0
    else
      Result := LongInt(Ad);
  end;

  function LoadN(Ad, Size: LongInt): QWord;
  var
    Kk: LongInt;
  begin
{$IFDEF ENDIAN_LITTLE}
    case Size of
      1: Exit(I.Mem[Ad]);
      2: Exit(PWord(@I.Mem[Ad])^);
      4: Exit(PLongWord(@I.Mem[Ad])^);
      8: Exit(PQWord(@I.Mem[Ad])^);
    end;
{$ENDIF}
    Result := 0;
    for Kk := Size - 1 downto 0 do
      Result := (Result shl 8) or I.Mem[Ad + Kk];
  end;

  procedure StoreN(Ad, Size: LongInt; V: QWord);
  var
    Kk: LongInt;
  begin
{$IFDEF ENDIAN_LITTLE}
    case Size of
      1: begin I.Mem[Ad] := Byte(V); Exit; end;
      2: begin PWord(@I.Mem[Ad])^ := Word(V); Exit; end;
      4: begin PLongWord(@I.Mem[Ad])^ := LongWord(V); Exit; end;
      8: begin PQWord(@I.Mem[Ad])^ := V; Exit; end;
    end;
{$ENDIF}
    for Kk := 0 to Size - 1 do
    begin
      I.Mem[Ad + Kk] := Byte(V);
      V := V shr 8;
    end;
  end;

  function MemSize(O: Byte): LongInt;
  begin
    case O of
      $29, $37: Result := 8;
      $28, $34, $35, $36, $3E: Result := 4;
      $2E, $2F, $32, $33, $3B, $3D: Result := 2;
    else
      Result := 1;
    end;
  end;

begin
  T := wtNone;
  Done := False;
  NImp := Length(I.M.Imports);
  if (Fn < 0) or (Fn >= NImp + Length(I.M.Funcs)) then
    Exit(wtIndex);
  if Fn < NImp then
  begin
    Ty := I.M.Types[I.M.Imports[Fn].TypeIdx];
    if I.SP < Ty.NP then
      Exit(wtStack);
    if not Assigned(I.HostCall) then
      Exit(wtHost);
    HostRes := 0;
    T := I.HostCall(I.Ctx, @I, I.HostOf[Fn], @I.Stack[I.SP - Ty.NP], Ty.NP, HostRes);
    if T <> wtNone then
      Exit(T);
    Dec(I.SP, Ty.NP);
    if Ty.NR = 1 then
    begin
      if I.SP >= WasmStackMax then
        Exit(wtStack);
      if Ty.RT = $7F then
        HostRes := HostRes and $FFFFFFFF;
      I.Stack[I.SP] := HostRes;
      Inc(I.SP);
    end;
    Exit(wtNone);
  end;
  Body := I.M.Bodies[Fn - NImp];
  Ty := I.M.Types[I.M.Funcs[Fn - NImp]];
  if I.Depth >= WasmDepthMax then
    Exit(wtDepth);
  if I.SP < Ty.NP then
    Exit(wtStack);
  Base := I.SP - Ty.NP;
  if Base + Ty.NP + Body.NLocals + 2 >= WasmStackMax then
    Exit(wtStack);
  for K := Ty.NP to Ty.NP + Body.NLocals - 1 do
    I.Stack[Base + K] := 0;
  I.SP := Base + Ty.NP + Body.NLocals;
  OpBase := I.SP;
  Inc(I.Depth);
  LBase := I.LP;
  PushLabel(2, Body.Stop, Ty.NR);
  if T <> wtNone then
    Exit(T);
  Pc := Body.Start;
  Code := PByte(Pointer(I.M.Data)) - 1;
  P := Pc;
  S := I.SP;
  Fl := I.Fuel;
  Stk := @I.Stack[0];
  while (not Done) and (T = wtNone) do
  begin
    Dec(Fl);
    if Fl <= 0 then
    begin
      I.Fuel := Fl;
      I.SP := S;
      Exit(wtFuel);
    end;
    Op := Code[P];
    Inc(P);
    Hot := True;
    case Op of
      $0B:
        if I.LP - 1 = LBase then
          Hot := False
        else
          Dec(I.LP);
      $02, $03:
        begin
          BT := Code[P];
          if I.LP >= WasmLabelMax then
            T := wtStack
          else
          begin
            if Op = $02 then
            begin
              I.Labels[I.LP].Kind := 0;
              I.Labels[I.LP].Cont := I.M.JEnd[P - 1] + 1;
              I.Labels[I.LP].Arity := Ord(BT <> $40);
            end
            else
            begin
              I.Labels[I.LP].Kind := 1;
              I.Labels[I.LP].Cont := P + 1;
              I.Labels[I.LP].Arity := 0;
            end;
            I.Labels[I.LP].Height := S;
            Inc(I.LP);
          end;
          Inc(P);
        end;
      $0C:
        begin
          BT := Code[P];
          Hot := False;
          if BT < $80 then
          begin
            Tg2 := I.LP - 1 - BT;
            if (Tg2 > LBase) and (Tg2 < I.LP) and (I.Labels[Tg2].Arity = 0)
              and (S >= I.Labels[Tg2].Height) then
            begin
              Hot := True;
              S := I.Labels[Tg2].Height;
              P := I.Labels[Tg2].Cont;
              if I.Labels[Tg2].Kind = 1 then
                I.LP := Tg2 + 1
              else
                I.LP := Tg2;
            end;
          end;
        end;
      $0D:
        begin
          BT := Code[P];
          Hot := False;
          if (BT < $80) and (S > OpBase) then
          begin
            if LongWord(Stk[S - 1]) = 0 then
            begin
              Hot := True;
              Dec(S);
              Inc(P);
            end
            else
            begin
              Tg2 := I.LP - 1 - BT;
              if (Tg2 > LBase) and (Tg2 < I.LP) and (I.Labels[Tg2].Arity = 0)
                and (S - 1 >= I.Labels[Tg2].Height) then
              begin
                Hot := True;
                S := I.Labels[Tg2].Height;
                P := I.Labels[Tg2].Cont;
                if I.Labels[Tg2].Kind = 1 then
                  I.LP := Tg2 + 1
                else
                  I.LP := Tg2;
              end;
            end;
          end;
        end;
      $20, $21, $22, $23, $24:
        begin
          BT := Code[P];
          if BT >= $80 then
            Hot := False
          else
          begin
            Inc(P);
            K := BT;
            case Op of
              $20:
                if S >= WasmStackMax then
                  T := wtStack
                else
                begin
                  Stk[S] := Stk[Base + K];
                  Inc(S);
                  { злиття двох ╕нструкц╕й в одну диспетчеризац╕ю: паливо зн╕ма╓ться за обидв╕,
                    а коли його не вистача╓ на другу, вона викону╓ться звичайним шляхом }
                  if (Fl > 1) and (S < WasmStackMax) and (Code[P] = $20) and (Code[P + 1] < $80) then
                  begin
                    Stk[S] := Stk[Base + Code[P + 1]];
                    Inc(S);
                    Inc(P, 2);
                    Dec(Fl);
                  end
                  else if (Fl > 1) and (S < WasmStackMax) and (Code[P] = $41) and (Code[P + 1] < $40) then
                  begin
                    Stk[S] := Code[P + 1];
                    Inc(S);
                    Inc(P, 2);
                    Dec(Fl);
                  end;
                end;
              $21:
                if S <= OpBase then
                  T := wtStack
                else
                begin
                  Dec(S);
                  Stk[Base + K] := Stk[S];
                end;
              $22:
                if S <= OpBase then
                  T := wtStack
                else
                  Stk[Base + K] := Stk[S - 1];
              $23:
                if S >= WasmStackMax then
                  T := wtStack
                else
                begin
                  Stk[S] := I.Globals[K];
                  Inc(S);
                end;
              $24:
                if S <= OpBase then
                  T := wtStack
                else
                begin
                  Dec(S);
                  I.Globals[K] := Stk[S];
                end;
            end;
          end;
        end;
      $41:
        begin
          BT := Code[P];
          if BT >= $80 then
            Hot := False
          else
          begin
            Inc(P);
            if (BT and $40) <> 0 then
              Q := QWord(LongWord(LongInt(BT) - 128))
            else
              Q := BT;
            if S >= WasmStackMax then
              T := wtStack
            else
            begin
              Stk[S] := Q;
              Inc(S);
            end;
          end;
        end;
      $45, $50:
        if S <= OpBase then
          T := wtStack
        else
        begin
          A := Stk[S - 1];
          if Op = $45 then
            A := A and $FFFFFFFF;
          if A = 0 then
            Stk[S - 1] := 1
          else
            Stk[S - 1] := 0;
        end;
      $46..$4F, $51..$5A:
        if S - 2 < OpBase then
          T := wtStack
        else
        begin
          B := Stk[S - 1];
          A := Stk[S - 2];
          Dec(S);
          if Op <= $4F then
            Stk[S - 1] := CmpOp(Op - $46, A, B, False)
          else
            Stk[S - 1] := CmpOp(Op - $51, A, B, True);
        end;
      $6A, $6B, $6C, $71, $72, $73, $7C, $7D, $7E, $83, $84, $85:
        if S - 2 < OpBase then
          T := wtStack
        else
        begin
          B := Stk[S - 1];
          A := Stk[S - 2];
          case Op of
            $6A: Q := (A + B) and $FFFFFFFF;
            $6B: Q := (A - B) and $FFFFFFFF;
            $6C: Q := (A * B) and $FFFFFFFF;
            $71, $83: Q := A and B;
            $72, $84: Q := A or B;
            $73, $85: Q := A xor B;
            $7C: Q := A + B;
            $7D: Q := A - B;
          else
            Q := A * B;
          end;
          if (Fl > 1) and (Code[P] = $21) and (Code[P + 1] < $80) then
          begin
            { арифметика й local.set разом }
            Dec(S, 2);
            Stk[Base + Code[P + 1]] := Q;
            Inc(P, 2);
            Dec(Fl);
          end
          else
          begin
            Dec(S);
            Stk[S - 1] := Q;
          end;
        end;
{$IFDEF ENDIAN_LITTLE}
      $28, $29:
        begin
          Sz := 4;
          if Op = $29 then
            Sz := 8;
          if (Code[P] >= $80) or (Code[P + 1] >= $80) then
            Hot := False
          else if S <= OpBase then
            T := wtStack
          else
          begin
            Inc(P, 2);
            Addr := 0;
            if Int64(Stk[S - 1] and $FFFFFFFF) + Int64(Code[P - 1]) + Sz > Length(I.Mem) then
              T := wtMemory
            else
            begin
              Addr := LongInt((Stk[S - 1] and $FFFFFFFF) + Code[P - 1]);
              if Sz = 4 then
                Stk[S - 1] := PLongWord(@I.Mem[Addr])^
              else
                Stk[S - 1] := PQWord(@I.Mem[Addr])^;
            end;
          end;
        end;
      $36, $37:
        begin
          Sz := 4;
          if Op = $37 then
            Sz := 8;
          if (Code[P] >= $80) or (Code[P + 1] >= $80) then
            Hot := False
          else if S - 2 < OpBase then
            T := wtStack
          else
          begin
            Inc(P, 2);
            if Int64(Stk[S - 2] and $FFFFFFFF) + Int64(Code[P - 1]) + Sz > Length(I.Mem) then
              T := wtMemory
            else
            begin
              Addr := LongInt((Stk[S - 2] and $FFFFFFFF) + Code[P - 1]);
              if Sz = 4 then
                PLongWord(@I.Mem[Addr])^ := LongWord(Stk[S - 1])
              else
                PQWord(@I.Mem[Addr])^ := Stk[S - 1];
              Dec(S, 2);
            end;
          end;
        end;
{$ENDIF}
    else
      Hot := False;
    end;
    if not Hot then
    begin
    OpPos := P - 1;
    Pc := P;
    I.SP := S;
    I.Fuel := Fl;
    case Op of
      $00: T := wtUnreachable;
      $01: ;
      $02, $03:
        begin
          BT := Code[Pc];
          Inc(Pc);
          if Op = $02 then
            PushLabel(0, I.M.JEnd[OpPos] + 1, Ord(BT <> $40))
          else
            PushLabel(1, Pc, 0);
        end;
      $04:
        begin
          BT := Code[Pc];
          Inc(Pc);
          X := LongWord(Pop);
          if T = wtNone then
          begin
            if X <> 0 then
              PushLabel(0, I.M.JEnd[OpPos] + 1, Ord(BT <> $40))
            else if I.M.JElse[OpPos] >= 0 then
            begin
              PushLabel(0, I.M.JEnd[OpPos] + 1, Ord(BT <> $40));
              Pc := I.M.JElse[OpPos] + 1;
            end
            else
              Pc := I.M.JEnd[OpPos] + 1;
          end;
        end;
      $05:
        begin
          Dec(I.LP);
          Pc := I.M.JEnd[OpPos] + 1;
        end;
      $0B:
        begin
          if I.LP - 1 = LBase then
            Finish
          else
            Dec(I.LP);
        end;
      $0C:
        begin
          N := LongInt(U32);
          Tgt := I.LP - 1 - N;
          { швидкий шлях: перех╕д без значень на м╕тку т╕╓╖ само╖ функц╕╖ }
          if (Tgt > LBase) and (Tgt < I.LP) and (I.Labels[Tgt].Arity = 0)
            and (I.SP >= I.Labels[Tgt].Height) then
          begin
            I.SP := I.Labels[Tgt].Height;
            Pc := I.Labels[Tgt].Cont;
            if I.Labels[Tgt].Kind = 1 then
              I.LP := Tgt + 1
            else
              I.LP := Tgt;
          end
          else
            Branch(N);
        end;
      $0D:
        begin
          N := LongInt(U32);
          if I.SP <= OpBase then
            T := wtStack
          else
          begin
            Dec(I.SP);
            if LongWord(I.Stack[I.SP]) <> 0 then
            begin
              Tgt := I.LP - 1 - N;
              if (Tgt > LBase) and (Tgt < I.LP) and (I.Labels[Tgt].Arity = 0)
                and (I.SP >= I.Labels[Tgt].Height) then
              begin
                I.SP := I.Labels[Tgt].Height;
                Pc := I.Labels[Tgt].Cont;
                if I.Labels[Tgt].Kind = 1 then
                  I.LP := Tgt + 1
                else
                  I.LP := Tgt;
              end
              else
                Branch(N);
            end;
          end;
        end;
      $0E:
        begin
          Cnt := LongInt(U32);
          X := LongWord(Pop);
          Tgt := 0;
          for K := 0 to Cnt do
          begin
            N := LongInt(U32);
            if ((K < Cnt) and (LongWord(K) = X)) or ((K = Cnt) and (X >= LongWord(Cnt))) then
              Tgt := N;
          end;
          if T = wtNone then
            Branch(Tgt);
        end;
      $0F: Branch(I.LP - 1 - LBase);
      $10:
        begin
          K := LongInt(U32);
          T := Exec(I, K);
        end;
      $11:
        begin
          K := LongInt(U32);
          Inc(Pc);
          X := LongWord(Pop);
          if T = wtNone then
          begin
            if X >= LongWord(Length(I.M.Table)) then
              T := wtIndex
            else if I.M.Table[X] < 0 then
              T := wtIndex
            else if not SameSig(FuncTy(I.M, I.M.Table[X]), I.M.Types[K]) then
              T := wtSig
            else
              T := Exec(I, I.M.Table[X]);
          end;
        end;
      $1A: Pop;
      $1B:
        begin
          X := LongWord(Pop);
          B := Pop;
          A := Pop;
          if T = wtNone then
          begin
            if X <> 0 then
              Push(A)
            else
              Push(B);
          end;
        end;
      $20:
        begin
          BT := Code[Pc];
          if BT < $80 then
          begin
            K := BT;
            Inc(Pc);
          end
          else
            K := LongInt(U32);
          if I.SP >= WasmStackMax then
            T := wtStack
          else
          begin
            I.Stack[I.SP] := I.Stack[Base + K];
            Inc(I.SP);
          end;
        end;
      $21:
        begin
          BT := Code[Pc];
          if BT < $80 then
          begin
            K := BT;
            Inc(Pc);
          end
          else
            K := LongInt(U32);
          if I.SP <= OpBase then
            T := wtStack
          else
          begin
            Dec(I.SP);
            I.Stack[Base + K] := I.Stack[I.SP];
          end;
        end;
      $22:
        begin
          BT := Code[Pc];
          if BT < $80 then
          begin
            K := BT;
            Inc(Pc);
          end
          else
            K := LongInt(U32);
          if I.SP <= OpBase then
            T := wtStack
          else
            I.Stack[Base + K] := I.Stack[I.SP - 1];
        end;
      $23:
        begin
          K := LongInt(U32);
          Push(I.Globals[K]);
        end;
      $24:
        begin
          K := LongInt(U32);
          A := Pop;
          if T = wtNone then
            I.Globals[K] := A;
        end;
      $28, $29, $2C..$35:
        begin
          Sz := MemSize(Op);
          Addr := MemAddr(Sz, False, V64);
          if T = wtNone then
          begin
            Q := LoadN(Addr, Sz);
            case Op of
              $2C, $2E: Q := SExt(Q, Sz * 8) and $FFFFFFFF;
              $30, $32, $34: Q := SExt(Q, Sz * 8);
            end;
            Push(Q);
          end;
        end;
      $36, $37, $3A..$3E:
        begin
          Sz := MemSize(Op);
          Addr := MemAddr(Sz, True, V64);
          if T = wtNone then
            StoreN(Addr, Sz, V64);
        end;
      $3F:
        begin
          Inc(Pc);
          Push(QWord(I.Pages));
        end;
      $40:
        begin
          Inc(Pc);
          A := Pop and $FFFFFFFF;
          if T = wtNone then
          begin
            if Int64(I.Pages) + Int64(A) <= I.MaxPages then
            begin
              SetLength(I.Mem, (I.Pages + LongInt(A)) * WasmPage);
              Push(QWord(I.Pages));
              Inc(I.Pages, LongInt(A));
            end
            else
              Push($FFFFFFFF);
          end;
        end;
      $41:
        begin
          BT := Code[Pc];
          if BT < $80 then
          begin
            Inc(Pc);
            if (BT and $40) <> 0 then
              Q := QWord(LongWord(LongInt(BT) - 128))
            else
              Q := BT;
          end
          else
            Q := QWord(LongWord(S32));
          if I.SP >= WasmStackMax then
            T := wtStack
          else
          begin
            I.Stack[I.SP] := Q;
            Inc(I.SP);
          end;
        end;
      $42: Push(S64);
      $45, $50:
        begin
          if I.SP <= OpBase then
            T := wtStack
          else
          begin
            A := I.Stack[I.SP - 1];
            if Op = $45 then
              A := A and $FFFFFFFF;
            if A = 0 then
              I.Stack[I.SP - 1] := 1
            else
              I.Stack[I.SP - 1] := 0;
          end;
        end;
      $46..$4F, $51..$5A:
        begin
          if I.SP - 2 < OpBase then
            T := wtStack
          else
          begin
            B := I.Stack[I.SP - 1];
            A := I.Stack[I.SP - 2];
            Dec(I.SP);
            if Op <= $4F then
              I.Stack[I.SP - 1] := CmpOp(Op - $46, A, B, False)
            else
              I.Stack[I.SP - 1] := CmpOp(Op - $51, A, B, True);
          end;
        end;
      $67..$69, $79..$7B:
        begin
          A := Pop;
          if T = wtNone then
          begin
            if Op <= $69 then
              Push(UnOp(Op - $67, A, False))
            else
              Push(UnOp(Op - $79, A, True));
          end;
        end;
      $6A..$78, $7C..$8A:
        begin
          if I.SP - 2 < OpBase then
            T := wtStack
          else
          begin
            B := I.Stack[I.SP - 1];
            A := I.Stack[I.SP - 2];
            case Op of
              $6A: Q := (A + B) and $FFFFFFFF;
              $6B: Q := (A - B) and $FFFFFFFF;
              $6C: Q := (A * B) and $FFFFFFFF;
              $71: Q := A and B;
              $72: Q := A or B;
              $73: Q := A xor B;
              $7C: Q := A + B;
              $7D: Q := A - B;
              $7E: Q := A * B;
              $83: Q := A and B;
              $84: Q := A or B;
              $85: Q := A xor B;
            else
              if Op <= $78 then
                T := BinOp(Op - $6A, A, B, False, Q)
              else
                T := BinOp(Op - $7C, A, B, True, Q);
            end;
            if T = wtNone then
            begin
              Dec(I.SP);
              I.Stack[I.SP - 1] := Q;
            end;
          end;
        end;
      $A7:
        begin
          A := Pop;
          Push(A and $FFFFFFFF);
        end;
      $AC:
        begin
          A := Pop;
          Push(SExt(A and $FFFFFFFF, 32));
        end;
      $AD:
        begin
          A := Pop;
          Push(A and $FFFFFFFF);
        end;
      $C0:
        begin
          A := Pop;
          Push(SExt(A, 8) and $FFFFFFFF);
        end;
      $C1:
        begin
          A := Pop;
          Push(SExt(A, 16) and $FFFFFFFF);
        end;
      $C2:
        begin
          A := Pop;
          Push(SExt(A, 8));
        end;
      $C3:
        begin
          A := Pop;
          Push(SExt(A, 16));
        end;
      $C4:
        begin
          A := Pop;
          Push(SExt(A, 32));
        end;
    else
      T := wtIndex;
    end;
    P := Pc;
    S := I.SP;
    Fl := I.Fuel;
    end;
  end;
  I.SP := S;
  I.Fuel := Fl;
  Result := T;
end;

function WasmInvoke(var I: TWasmInst; Fn: LongInt; const Args: array of QWord;
  out Res: QWord; out HasRes: Boolean): TWasmTrap;
var
  K, NImp: LongInt;
  Ty: TWasmFuncType;
begin
  Res := 0;
  HasRes := False;
  NImp := Length(I.M.Imports);
  if (Fn < 0) or (Fn >= NImp + Length(I.M.Funcs)) then
    Exit(wtIndex);
  Ty := FuncTy(I.M, Fn);
  if Length(Args) <> Ty.NP then
    Exit(wtIndex);
  I.SP := 0;
  I.LP := 0;
  I.Depth := 0;
  for K := 0 to High(Args) do
  begin
    if Ty.P[K] = $7F then
      I.Stack[I.SP] := Args[K] and $FFFFFFFF
    else
      I.Stack[I.SP] := Args[K];
    Inc(I.SP);
  end;
  Result := Exec(I, Fn);
  if (Result = wtNone) and (Ty.NR = 1) and (I.SP > 0) then
  begin
    Res := I.Stack[I.SP - 1];
    HasRes := True;
  end;
end;

function WasmInstantiate(const M: TWasmModule; var I: TWasmInst; Resolve: TWasmResolve;
  HostCall: TWasmHostCall; Ctx: Pointer; Fuel: Int64; MaxPages: LongInt): string;
var
  K, Cap: LongInt;
  Dummy: QWord;
  HasR: Boolean;
  T: TWasmTrap;
  Seg: TWasmSeg;
  J: LongInt;
begin
  I.M := M;
  I.Ctx := Ctx;
  I.HostCall := HostCall;
  I.Fuel := Fuel;
  I.SP := 0;
  I.LP := 0;
  I.Depth := 0;
  SetLength(I.HostOf, Length(M.Imports));
  for K := 0 to High(M.Imports) do
  begin
    I.HostOf[K] := -1;
    if Assigned(Resolve) then
      I.HostOf[K] := Resolve(Ctx, M.Imports[K].ModName, M.Imports[K].Name);
    if I.HostOf[K] < 0 then
      Exit(#$CD#$CF#$C4#$D5#$CC#$C0' '#$CE#$C5' '#$D7#$C9#$C4#$C1#$CE#$CF' '#$A6#$CD#$D0#$CF#$D2#$D4' ' + M.Imports[K].ModName + '.' + M.Imports[K].Name);
  end;
  SetLength(I.Globals, Length(M.Globals));
  for K := 0 to High(M.Globals) do
    I.Globals[K] := M.Globals[K].Init;
  Cap := MaxPages;
  if (Cap <= 0) or (Cap > WasmPagesCap) then
    Cap := WasmPagesCap;
  SetLength(I.Mem, 0);
  I.Pages := 0;
  I.MaxPages := Cap;
  if M.HasMem then
  begin
    if M.MemMin > Cap then
      Exit(#$D0#$C1#$CD''''#$D1#$D4#$A6' '#$D0#$CF#$D4#$D2#$A6#$C2#$CE#$CF' ' + IntStr(M.MemMin) + ' '#$D3#$D4#$CF#$D2#$A6#$CE#$CF#$CB', '#$C4#$CF#$DA#$D7#$CF#$CC#$C5#$CE#$CF' ' + IntStr(Cap));
    if (M.MemMax >= 0) and (M.MemMax < Cap) then
      I.MaxPages := M.MemMax;
    SetLength(I.Mem, M.MemMin * WasmPage);
    I.Pages := M.MemMin;
    for K := 0 to High(M.Segs) do
    begin
      Seg := M.Segs[K];
      if Int64(Seg.Off) + Seg.Len > Length(I.Mem) then
        Exit(#$D3#$C5#$C7#$CD#$C5#$CE#$D4' '#$C4#$C1#$CE#$C9#$C8' '#$D7#$C9#$C8#$CF#$C4#$C9#$D4#$D8' '#$DA#$C1' '#$D0#$C1#$CD''''#$D1#$D4#$D8'');
      for J := 0 to Seg.Len - 1 do
        I.Mem[Seg.Off + J] := Byte(M.Data[Seg.Pos + J]);
    end;
  end;
  if M.StartFunc >= 0 then
  begin
    T := WasmInvoke(I, M.StartFunc, [], Dummy, HasR);
    if T <> wtNone then
      Exit('start: ' + WasmTrapText(T));
  end;
  Result := '';
end;

end.
