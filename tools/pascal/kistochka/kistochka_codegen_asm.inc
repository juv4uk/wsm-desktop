{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Вбудований асемблер кодогенератора. Його включає kistochka_codegen.pas:
  асемблер користується Emit, Fail і таблицями символів звідти. }

{ ---------- вбудований асемблер (Intel, вузький профіль) ---------- }

const
  AsmRegs64: array[0..15] of PChar = ('rax', 'rcx', 'rdx', 'rbx', 'rsp', 'rbp',
    'rsi', 'rdi', 'r8', 'r9', 'r10', 'r11', 'r12', 'r13', 'r14', 'r15');
  AsmRegs32: array[0..15] of PChar = ('eax', 'ecx', 'edx', 'ebx', 'esp', 'ebp',
    'esi', 'edi', 'r8d', 'r9d', 'r10d', 'r11d', 'r12d', 'r13d', 'r14d', 'r15d');
  AsmRegs16: array[0..15] of PChar = ('ax', 'cx', 'dx', 'bx', 'sp', 'bp', 'si',
    'di', 'r8w', 'r9w', 'r10w', 'r11w', 'r12w', 'r13w', 'r14w', 'r15w');
  AsmRegs8: array[0..15] of PChar = ('al', 'cl', 'dl', 'bl', 'spl', 'bpl',
    'sil', 'dil', 'r8b', 'r9b', 'r10b', 'r11b', 'r12b', 'r13b', 'r14b', 'r15b');
  MaxAsmLabels = 32;
  MaxAsmFixups = 64;

type
  TAsmOperandKind = (aoNone, aoRegister, aoImmediate, aoVariable,
    aoMemReg, aoMemVar, aoMemRoutine, aoSegment, aoControl);

  TAsmOperand = record
    Kind: TAsmOperandKind;
    Reg, Bits: LongInt;
    Value: QWord;
    Negative: Boolean;
    Routine: LongInt;
    { Пам'ять [Base + Index*Scale + Disp]: Base у Reg, Index = -1, коли нема. }
    Index, Scale: LongInt;
    Disp: Int64;
    Symbol: TSymbol;
    { [rip + змінна] на Linux: справжня rip-відносна адреса .bss, а не
      r15-база. У UEFI-цілі глобальні лежать у рамці на стеку, тож там
      лишається r15-адресація. }
    RipRel: Boolean;
  end;

function AsmRegister(Offset, Length: LongInt; out Index, Bits: LongInt): Boolean;
var
  I: LongInt;
begin
  AsmRegister := True;
  for I := 0 to 15 do
  begin
    if WordIs(Offset, Length, AsmRegs64[I]) then begin Index := I; Bits := 64; Exit; end;
    if WordIs(Offset, Length, AsmRegs32[I]) then begin Index := I; Bits := 32; Exit; end;
    if WordIs(Offset, Length, AsmRegs16[I]) then begin Index := I; Bits := 16; Exit; end;
    if WordIs(Offset, Length, AsmRegs8[I]) then begin Index := I; Bits := 8; Exit; end;
  end;
  AsmRegister := False;
end;

procedure AsmRex(Wide: Boolean; R, B: LongInt; Force: Boolean);
var
  Value: Byte;
begin
  Value := $40 or ((R shr 3) and 1) shl 2 or ((B shr 3) and 1);
  if Wide then
    Value := Value or 8;
  if (Value <> $40) or Force then
    Emit(Value);
end;

{ spl, bpl, sil, dil без REX читалися б як ah..bh. }
function AsmNeedsRex(Bits, Reg: LongInt): Boolean;
begin
  AsmNeedsRex := (Bits = 8) and (Reg >= 4) and (Reg <= 7);
end;

procedure AsmStatement(Node: TAstNodeId; NoFrame: Boolean);
var
  Lex: TLexer;
  Tok, Next: TToken;
  Base: LongInt;
  LabelOffset, LabelLength, LabelPosition: array[0..MaxAsmLabels - 1] of LongInt;
  LabelCount: LongInt;
  FixLabel, FixPosition: array[0..MaxAsmFixups - 1] of LongInt;
  FixCount: LongInt;
  A, B: TAsmOperand;
  I, Index: LongInt;
  Done: Boolean;
  SourceText: PChar;
  SourceLength: LongInt;
  AttText: array[0..8191] of Char;

  function TokOffset(const T: TToken): LongInt;
  begin
    TokOffset := Base + T.Offset;
  end;

  function Mnemonic(const T: TToken; Spelling: PChar): Boolean;
  begin
    Mnemonic := WordIs(TokOffset(T), T.Length, Spelling);
  end;

  function FindLabel(Offset, Length: LongInt): LongInt;
  var
    K: LongInt;
  begin
    for K := 0 to LabelCount - 1 do
      if SameName(PtrInt(Text) + LabelOffset[K], LabelLength[K], Offset,
        Length) then
        Exit(K);
    FindLabel := -1;
  end;

  { [reg + reg*scale + зсув], [Змінна + зсув], [rip + Змінна], [rip + Підпрограма].
    Змінні адресуються через r15 чи rbp, тож rip-форма для них - та сама адреса. }
  procedure ReadMemory(var Op: TAsmOperand);
  var
    T, NameTok: TToken;
    Slot, Reg, Bits, Sign: LongInt;
    Found: TSymbol;
    Rip, HasName, Done: Boolean;
    Base: LongInt;
  begin
    Rip := False;
    HasName := False;
    Done := False;
    Sign := 1;
    Base := -1;
    T := LexerNext(Lex);
    repeat
      if T.Kind = tkAt then
      begin
        { [rip + @мітка]: адреса локальної мітки того самого asm-блоку. }
        NameTok := LexerNext(Lex);
        if (NameTok.Kind <> tkIdentifier) or not Rip or HasName then
        begin
          Fail(ceUnsupported, Node);
          Exit;
        end;
        HasName := True;
        Op.Routine := -1;
        Op.Value := QWord(TokOffset(NameTok) * 256 + NameTok.Length);
        T := LexerNext(Lex);
        if T.Kind <> tkRBracket then
          Fail(ceUnsupported, Node)
        else
          Op.Kind := aoMemRoutine;
        Exit;
      end
      else if T.Kind = tkInteger then
      begin
        Op.Disp := Op.Disp + Sign * Int64(T.NumberValue);
        T := LexerNext(Lex);
      end
      else if T.Kind = tkIdentifier then
      begin
        if Mnemonic(T, 'rip') then
        begin
          Rip := True;
          T := LexerNext(Lex);
        end
        else if AsmRegister(TokOffset(T), T.Length, Reg, Bits) then
        begin
          if (Bits <> 64) or (Sign < 0) then
          begin
            Fail(ceUnsupported, Node);
            Exit;
          end;
          T := LexerNext(Lex);
          if T.Kind = tkStar then
          begin
            T := LexerNext(Lex);
            if (T.Kind <> tkInteger) or
               not ((T.NumberValue = 1) or (T.NumberValue = 2) or
                    (T.NumberValue = 4) or (T.NumberValue = 8)) or
               (Op.Index >= 0) or (Reg = 4) then
            begin
              Fail(ceUnsupported, Node);
              Exit;
            end;
            Op.Index := Reg;
            Op.Scale := T.NumberValue;
            T := LexerNext(Lex);
          end
          else if Base < 0 then
            Base := Reg
          else if (Op.Index < 0) and (Reg <> 4) then
          begin
            Op.Index := Reg;
            Op.Scale := 1;
          end
          else
          begin
            Fail(ceUnsupported, Node);
            Exit;
          end;
        end
        else
        begin
          if HasName then
          begin
            Fail(ceUnsupported, Node);
            Exit;
          end;
          HasName := True;
          NameTok := T;
          T := LexerNext(Lex);
        end;
      end
      else
      begin
        Fail(ceUnsupported, Node);
        Exit;
      end;
      if T.Kind = tkRBracket then
        Done := True
      else if T.Kind = tkPlus then
      begin
        Sign := 1;
        T := LexerNext(Lex);
      end
      else if T.Kind = tkMinus then
      begin
        Sign := -1;
        T := LexerNext(Lex);
      end
      else
      begin
        Fail(ceUnsupported, Node);
        Exit;
      end;
    until Done;
    if HasName then
    begin
      if (Base >= 0) or (Op.Index >= 0) then
      begin
        Fail(ceUnsupported, Node);
        Exit;
      end;
      Slot := FindLocal(TokOffset(NameTok), NameTok.Length);
      if Slot >= 0 then
        Found := Locals[Slot]
      else
      begin
        Slot := FindGlobal(TokOffset(NameTok), NameTok.Length);
        if Slot >= 0 then
          Found := Globals[Slot];
      end;
      if (Slot >= 0) and not Found.IsConst and (Found.Place <> plReference) then
      begin
        Op.Kind := aoMemVar;
        Op.Symbol := Found;
        { [rip + Змінна] на Linux - справжня rip-відносна адреса: r15 може
          бути зайнятий чужим значенням (kernel/src/wsm.vmx.pas RunGuest
          кладе в r15 регістр гостя, тож [r15+disp] вів би в нікуди). }
        Op.RipRel := Rip and (Found.Place = plGlobal) and (Target = ctLinux);
      end
      else
      begin
        Op.Routine := FindRoutine(TokOffset(NameTok), NameTok.Length);
        Op.Value := 0;
        if (Op.Routine >= 0) and Rip and (Op.Disp = 0) then
          Op.Kind := aoMemRoutine
        else
          Fail(ceUnknownName, Node);
      end;
    end
    else if Base >= 0 then
    begin
      Op.Kind := aoMemReg;
      Op.Reg := Base;
    end
    else
      Fail(ceUnsupported, Node);
  end;

  procedure ReadOperand(out Op: TAsmOperand);
  var
    T: TToken;
    Slot: LongInt;
    Found: TSymbol;
  begin
    Op.Kind := aoNone;
    Op.Reg := 0;
    Op.Bits := 0;
    Op.Value := 0;
    Op.Negative := False;
    Op.Routine := -1;
    Op.Index := -1;
    Op.Scale := 1;
    Op.Disp := 0;
    Op.RipRel := False;
    T := LexerNext(Lex);
    { Префікс розміру: qword ptr, dword ptr, word ptr, byte ptr. }
    while (T.Kind in [tkByte, tkWord, tkLongWord, tkQWord]) or
          Mnemonic(T, 'dword') or Mnemonic(T, 'ptr') do
    begin
      if T.Kind = tkByte then Op.Bits := 8
      else if T.Kind = tkWord then Op.Bits := 16
      else if (T.Kind = tkLongWord) or Mnemonic(T, 'dword') then Op.Bits := 32
      else if T.Kind = tkQWord then Op.Bits := 64;
      T := LexerNext(Lex);
    end;
    if T.Kind = tkMinus then
    begin
      T := LexerNext(Lex);
      if T.Kind <> tkInteger then
        Fail(ceUnsupported, Node)
      else
      begin
        Op.Kind := aoImmediate;
        Op.Negative := True;
        Op.Value := QWord(-Int64(T.NumberValue));
      end;
    end
    else if T.Kind = tkLBracket then
      ReadMemory(Op)
    else if T.Kind = tkInteger then
    begin
      Op.Kind := aoImmediate;
      Op.Value := T.NumberValue;
    end
    else if T.Kind = tkIdentifier then
    begin
      if AsmRegister(TokOffset(T), T.Length, Op.Reg, Op.Bits) then
        Op.Kind := aoRegister
      else
      begin
        { Сегментні регістри: у 64-бітному режимі їх шість, і читаються вони
          лише через mov r16, sreg. kernel/src/wsm.kernel_irq.pas має
          `mov ax, cs`, тож без цього розпізнавання кодогенерація відмовляла
          ceUnknownName на слові cs - не на змінній і не на інструкції.
          Окремої підпрограми немає навмисно: kistochka_codegen.pas стоїть
          упритул до KISTOCHKA_MAX_ROUTINES, і зайва функція валить
          самозбір власного модуля кодогенерації (ceTooLarge). }
        { cr0, cr2, cr3, cr4: лише читання через mov r64. }
        Index := -1;
        if WordIs(TokOffset(T), T.Length, 'cr0') then
          Index := 0
        else if WordIs(TokOffset(T), T.Length, 'cr2') then
          Index := 2
        else if WordIs(TokOffset(T), T.Length, 'cr3') then
          Index := 3
        else if WordIs(TokOffset(T), T.Length, 'cr4') then
          Index := 4;
        if Index >= 0 then
        begin
          Op.Kind := aoControl;
          Op.Reg := Index;
          Op.Bits := 64;
          Exit;
        end;
        if WordIs(TokOffset(T), T.Length, 'es') then
          Index := 0
        else if WordIs(TokOffset(T), T.Length, 'cs') then
          Index := 1
        else if WordIs(TokOffset(T), T.Length, 'ss') then
          Index := 2
        else if WordIs(TokOffset(T), T.Length, 'ds') then
          Index := 3
        else if WordIs(TokOffset(T), T.Length, 'fs') then
          Index := 4
        else if WordIs(TokOffset(T), T.Length, 'gs') then
          Index := 5;
        if Index >= 0 then
        begin
          Op.Kind := aoSegment;
          Op.Reg := Index;
          Op.Bits := 16;
          Exit;
        end;
        { Змінна: локальна чи глобальна, цілого розміру регістра. }
        Slot := FindLocal(TokOffset(T), T.Length);
        if Slot >= 0 then
          Found := Locals[Slot]
        else
        begin
          Slot := FindGlobal(TokOffset(T), T.Length);
          if Slot >= 0 then
            Found := Globals[Slot];
        end;
        if (Slot >= 0) and Found.IsConst then
        begin
          { Константа в операнді asm: FPC ставить її значення
            безпосередньо, напр. `mov eax, Magic`. Раніше таке ім'я
            відкидалося як ceUnknownName - саме на цьому падав
            kernel/src/wsm.vmmouse.pas (Magic = LongWord($564D5868)).
            Значення вже згорнуте в ConstExpr, обчислювати нічого. }
          Op.Kind := aoImmediate;
          Op.Value := QWord(Found.ConstExpr.Value);
          if Found.TypeId <> ttNone then
            Op.Bits := TypeBits(Found.TypeId)
          else
            Op.Bits := 32;
        end
        else if (Slot < 0) or (Found.TypeId = ttNone) or
                (Found.Place = plReference) then
          Fail(ceUnknownName, Node)
        else
        begin
          Op.Kind := aoVariable;
          Op.Symbol := Found;
          Op.Bits := TypeBits(Found.TypeId);
        end;
      end;
    end
    else
      Fail(ceUnsupported, Node);
  end;

  procedure ReadComma;
  var
    T: TToken;
  begin
    T := LexerNext(Lex);
    if T.Kind <> tkComma then
      Fail(ceUnsupported, Node);
  end;

  { r15 - база глобальних, rsp/rbp - кадр підпрограми. У суцільному
    asm-тілі (assembler; nostackframe) кадру немає й генератор довкола тіла
    нічого не пише, крім ret, тож r15 там вільний, як і rsp/rbp: його
    зберігають і міняють самі (kernel/src/wsm.vmx.pas RunGuest кладе в r15
    регістр гостя, GuestCode - позначку). У звичайній підпрограмі й у
    вбудованому asm усередині неї запис у r15 лишається забороненим. }
  function IsProtected(const Op: TAsmOperand): Boolean;
  begin
    IsProtected := not NoFrame and ((Op.Reg = 15) or (Op.Reg = 4) or
      (Op.Reg = 5));
  end;

  procedure Memory(const Op: TAsmOperand; Reg: LongInt; Load: Boolean);
  var
    BaseReg: LongInt;
    Wide: Boolean;
    Bits: LongInt;
  begin
    Bits := Op.Bits;
    if Op.Symbol.Place = plGlobal then
      BaseReg := 15
    else
      BaseReg := 5;
    if Bits = 16 then
      Emit($66);
    Wide := Bits = 64;
    AsmRex(Wide, Reg, BaseReg, AsmNeedsRex(Bits, Reg));
    if Bits = 8 then
    begin
      if Load then Emit($8A) else Emit($88);
    end
    else
    begin
      if Load then Emit($8B) else Emit($89);
    end;
    Emit($80 or ((Reg and 7) shl 3) or (BaseReg and 7));
    EmitNumber(LongWord(Op.Symbol.Displacement), 4);
  end;

  function IsMemory(const Op: TAsmOperand): Boolean;
  begin
    IsMemory := (Op.Kind = aoMemReg) or (Op.Kind = aoMemVar);
  end;

  { База, індекс і повний зсув операнда-пам'яті. Змінні - через r15 чи rbp. }
  procedure MemParts(const M: TAsmOperand; out BaseReg, IndexReg: LongInt;
    out Displacement: Int64);
  begin
    IndexReg := M.Index;
    if M.RipRel then
    begin
      BaseReg := 0;                 { mod 00, rm 101: бази немає, є disp32 }
      IndexReg := -1;
      Displacement := 0;
    end
    else if M.Kind = aoMemVar then
    begin
      if M.Symbol.Place = plGlobal then BaseReg := 15 else BaseReg := 5;
      Displacement := Int64(M.Symbol.Displacement) + M.Disp;
    end
    else
    begin
      BaseReg := M.Reg;
      Displacement := M.Disp;
    end;
  end;

  { [66] REX для операнда-пам'яті; RegField - регістр у полі reg (або цифра групи). }
  procedure MemPrefix(Bits, RegField: LongInt; const M: TAsmOperand;
    ForceRex: Boolean);
  var
    BaseReg, IndexReg: LongInt;
    Displacement: Int64;
    Value: Byte;
  begin
    MemParts(M, BaseReg, IndexReg, Displacement);
    if Bits = 16 then
      Emit($66);
    Value := $40 or ((RegField shr 3) and 1) shl 2;
    if Bits = 64 then
      Value := Value or 8;
    if (IndexReg >= 8) then
      Value := Value or 2;
    if BaseReg >= 8 then
      Value := Value or 1;
    if (Value <> $40) or ForceRex then
      Emit(Value);
  end;

  { ModRM, SIB і зсув. rbp/r13 без зсуву потребують disp8; rsp/r12 - SIB. }
  procedure MemModRm(RegField: LongInt; const M: TAsmOperand);
  var
    BaseReg, IndexReg, ModBits, ScaleBits: LongInt;
    Displacement: Int64;
    Wide: Boolean;
  begin
    if M.RipRel then
    begin
      Emit(((RegField and 7) shl 3) or 5);   { [rip + disp32], дописується в кінці }
      if RipFixCount >= MaxAsmRipFixups then
      begin
        if Failure = ceNone then
          Failure := ceTooLarge;
        EmitNumber(0, 4);
      end
      else
      begin
        RipFixPosition[RipFixCount] := Size;
        RipFixDisp[RipFixCount] := M.Symbol.Displacement;
        RipFixPending := RipFixCount;
        Inc(RipFixCount);
        EmitNumber(0, 4);
      end;
      Exit;
    end;
    MemParts(M, BaseReg, IndexReg, Displacement);
    Wide := M.Kind = aoMemVar;
    if Wide then
      ModBits := $80
    else if (Displacement = 0) and ((BaseReg and 7) <> 5) then
      ModBits := $00
    else if (Displacement >= -128) and (Displacement <= 127) then
      ModBits := $40
    else
      ModBits := $80;
    if (IndexReg >= 0) or ((BaseReg and 7) = 4) then
    begin
      Emit(ModBits or ((RegField and 7) shl 3) or 4);
      case M.Scale of
        2: ScaleBits := 1;
        4: ScaleBits := 2;
        8: ScaleBits := 3;
      else
        ScaleBits := 0;
      end;
      if IndexReg < 0 then
        IndexReg := 4;
      Emit((ScaleBits shl 6) or ((IndexReg and 7) shl 3) or (BaseReg and 7));
    end
    else
      Emit(ModBits or ((RegField and 7) shl 3) or (BaseReg and 7));
    if ModBits = $40 then
      Emit(Byte(Displacement))
    else if ModBits = $80 then
      EmitNumber(QWord(Displacement), 4);
  end;

  { Розрядність операції з пам'яттю: з регістра, або з префікса `qword ptr`. }
  function MemoryBits(const M, Other: TAsmOperand): LongInt;
  begin
    if Other.Kind = aoRegister then
      MemoryBits := Other.Bits
    else
      MemoryBits := M.Bits;
  end;

  procedure ImmediateRange(const B: TAsmOperand; Bits: LongInt);
  begin
    if ((not B.Negative) and (((Bits = 8) and (B.Value > $FF)) or
        ((Bits = 16) and (B.Value > $FFFF)) or
        ((Bits = 32) and (B.Value > $FFFFFFFF)) or
        ((Bits = 64) and (B.Value > $7FFFFFFF)))) or
       (B.Negative and (Int64(B.Value) < -2147483648)) then
      Fail(ceNumberRange, Node);
  end;

  { mov з пам'яттю: reg<-mem (8A/8B), mem<-reg (88/89), mem<-число (C6/C7 /0). }
  procedure DoMoveMemory;
  var
    Bits: LongInt;
  begin
    if (A.Kind = aoRegister) and IsMemory(B) then
    begin
      Bits := A.Bits;
      if ((B.Bits <> 0) and (B.Bits <> Bits)) or IsProtected(A) then
      begin
        Fail(ceTypeMismatch, Node);
        Exit;
      end;
      MemPrefix(Bits, A.Reg, B, AsmNeedsRex(Bits, A.Reg));
      if Bits = 8 then Emit($8A) else Emit($8B);
      MemModRm(A.Reg, B);
    end
    else if IsMemory(A) and (B.Kind = aoRegister) then
    begin
      Bits := B.Bits;
      if (A.Bits <> 0) and (A.Bits <> Bits) then
      begin
        Fail(ceTypeMismatch, Node);
        Exit;
      end;
      MemPrefix(Bits, B.Reg, A, AsmNeedsRex(Bits, B.Reg));
      if Bits = 8 then Emit($88) else Emit($89);
      MemModRm(B.Reg, A);
    end
    else if IsMemory(A) and (B.Kind = aoImmediate) and (A.Bits <> 0) then
    begin
      Bits := A.Bits;
      ImmediateRange(B, Bits);
      if Failure <> ceNone then
        Exit;
      MemPrefix(Bits, 0, A, False);
      if Bits = 8 then Emit($C6) else Emit($C7);
      MemModRm(0, A);
      if Bits = 64 then EmitNumber(B.Value, 4) else EmitNumber(B.Value, Bits div 8);
    end
    else
      Fail(ceUnsupported, Node);
  end;

  { add/or/and/sub/xor/cmp з пам'яттю. }
  procedure DoAluMemory(Digit, Base: Byte);
  var
    Bits: LongInt;
    V: Int64;
  begin
    if (A.Kind = aoRegister) and IsMemory(B) then
    begin
      Bits := A.Bits;
      if ((B.Bits <> 0) and (B.Bits <> Bits)) or (IsProtected(A) and (Digit <> 7)) then
      begin
        Fail(ceTypeMismatch, Node);
        Exit;
      end;
      MemPrefix(Bits, A.Reg, B, AsmNeedsRex(Bits, A.Reg));
      if Bits = 8 then Emit(Base + 2) else Emit(Base + 3);
      MemModRm(A.Reg, B);
    end
    else if IsMemory(A) and (B.Kind = aoRegister) then
    begin
      Bits := B.Bits;
      if (A.Bits <> 0) and (A.Bits <> Bits) then
      begin
        Fail(ceTypeMismatch, Node);
        Exit;
      end;
      MemPrefix(Bits, B.Reg, A, AsmNeedsRex(Bits, B.Reg));
      if Bits = 8 then Emit(Base) else Emit(Base + 1);
      MemModRm(B.Reg, A);
    end
    else if IsMemory(A) and (B.Kind = aoImmediate) and (A.Bits <> 0) then
    begin
      Bits := A.Bits;
      ImmediateRange(B, Bits);
      if Failure <> ceNone then
        Exit;
      V := Int64(B.Value);
      MemPrefix(Bits, Digit, A, False);
      if Bits = 8 then
      begin
        Emit($80);
        MemModRm(Digit, A);
        Emit(Byte(V));
      end
      else if (V >= -128) and (V <= 127) then
      begin
        Emit($83);
        MemModRm(Digit, A);
        Emit(Byte(V));
      end
      else
      begin
        Emit($81);
        MemModRm(Digit, A);
        if Bits = 16 then EmitNumber(QWord(V), 2) else EmitNumber(QWord(V), 4);
      end;
    end
    else
      Fail(ceUnsupported, Node);
  end;

  { add/or/and/sub/xor/cmp: reg, reg одного розміру або reg, число.
    Digit - поле /r групи 80/81/83, Base - код форми "r/m, r" для 8 біт. }
  procedure DoAlu(Digit, Base: Byte);
  var
    Bits: LongInt;
    V: Int64;
  begin
    ReadOperand(A);
    ReadComma;
    ReadOperand(B);
    if Failure <> ceNone then
      Exit;
    if IsMemory(A) or IsMemory(B) then
    begin
      DoAluMemory(Digit, Base);
      Exit;
    end;
    if (A.Kind <> aoRegister) or ((B.Kind <> aoRegister) and
       (B.Kind <> aoImmediate)) then
    begin
      Fail(ceUnsupported, Node);
      Exit;
    end;
    Bits := A.Bits;
    if IsProtected(A) and (Digit <> 7) then
    begin
      Fail(ceUnsupported, Node);
      Exit;
    end;
    if B.Kind = aoRegister then
    begin
      if B.Bits <> Bits then
      begin
        Fail(ceTypeMismatch, Node);
        Exit;
      end;
      if Bits = 16 then
        Emit($66);
      AsmRex(Bits = 64, B.Reg, A.Reg,
        AsmNeedsRex(Bits, A.Reg) or AsmNeedsRex(Bits, B.Reg));
      if Bits = 8 then Emit(Base) else Emit(Base + 1);
      Emit($C0 or ((B.Reg and 7) shl 3) or (A.Reg and 7));
      Exit;
    end;
    V := Int64(B.Value);
    if ((not B.Negative) and (((Bits = 8) and (B.Value > $FF)) or
        ((Bits = 16) and (B.Value > $FFFF)) or
        ((Bits = 32) and (B.Value > $FFFFFFFF)) or
        ((Bits = 64) and (B.Value > $7FFFFFFF)))) or
       (B.Negative and (V < -2147483648)) then
    begin
      Fail(ceNumberRange, Node);
      Exit;
    end;
    if Bits = 16 then
      Emit($66);
    AsmRex(Bits = 64, 0, A.Reg, AsmNeedsRex(Bits, A.Reg));
    if Bits = 8 then
    begin
      Emit($80);
      Emit($C0 or (Digit shl 3) or (A.Reg and 7));
      Emit(Byte(V));
    end
    else if (V >= -128) and (V <= 127) then
    begin
      Emit($83);
      Emit($C0 or (Digit shl 3) or (A.Reg and 7));
      Emit(Byte(V));
    end
    else
    begin
      Emit($81);
      Emit($C0 or (Digit shl 3) or (A.Reg and 7));
      if Bits = 16 then EmitNumber(QWord(V), 2) else EmitNumber(QWord(V), 4);
    end;
  end;

  { test reg, reg; test reg, число. Exchange: xchg [пам'ять], reg (86/87). }
  procedure DoTest(Exchange: Boolean);
  begin
    ReadOperand(A);
    ReadComma;
    ReadOperand(B);
    if Failure <> ceNone then
      Exit;
    if Exchange then
    begin
      if not IsMemory(A) or (B.Kind <> aoRegister) or IsProtected(B) or
         ((A.Bits <> 0) and (A.Bits <> B.Bits)) then
      begin
        Fail(ceUnsupported, Node);
        Exit;
      end;
      MemPrefix(B.Bits, B.Reg, A, AsmNeedsRex(B.Bits, B.Reg));
      if B.Bits = 8 then Emit($86) else Emit($87);
      MemModRm(B.Reg, A);
      Exit;
    end;
    if (A.Kind = aoRegister) and (B.Kind = aoImmediate) then
    begin
      ImmediateRange(B, A.Bits);
      if Failure <> ceNone then
        Exit;
      if A.Bits = 16 then
        Emit($66);
      AsmRex(A.Bits = 64, 0, A.Reg, AsmNeedsRex(A.Bits, A.Reg));
      if A.Bits = 8 then Emit($F6) else Emit($F7);
      Emit($C0 or (A.Reg and 7));
      if A.Bits = 64 then EmitNumber(B.Value, 4)
      else EmitNumber(B.Value, A.Bits div 8);
      Exit;
    end;
    if (A.Kind <> aoRegister) or (B.Kind <> aoRegister) or (A.Bits <> B.Bits) then
    begin
      Fail(ceUnsupported, Node);
      Exit;
    end;
    if A.Bits = 16 then
      Emit($66);
    AsmRex(A.Bits = 64, B.Reg, A.Reg,
      AsmNeedsRex(A.Bits, A.Reg) or AsmNeedsRex(A.Bits, B.Reg));
    if A.Bits = 8 then Emit($84) else Emit($85);
    Emit($C0 or ((B.Reg and 7) shl 3) or (A.Reg and 7));
  end;

  { inc/dec/not/neg reg: FE/FF (/0 /1), F6/F7 (/2 /3). }
  procedure DoUnary(Short, Long, Digit: Byte);
  begin
    ReadOperand(A);
    if Failure <> ceNone then
      Exit;
    if IsMemory(A) and (A.Bits <> 0) then
    begin
      MemPrefix(A.Bits, Digit, A, False);
      if A.Bits = 8 then Emit(Short) else Emit(Long);
      MemModRm(Digit, A);
      Exit;
    end;
    if (A.Kind <> aoRegister) or IsProtected(A) then
    begin
      Fail(ceUnsupported, Node);
      Exit;
    end;
    if A.Bits = 16 then
      Emit($66);
    AsmRex(A.Bits = 64, 0, A.Reg, AsmNeedsRex(A.Bits, A.Reg));
    if A.Bits = 8 then Emit(Short) else Emit(Long);
    Emit($C0 or (Digit shl 3) or (A.Reg and 7));
  end;

  { shl/shr r/m, imm8 або cl: C0/C1 /4 (shl) і /5 (shr) з imm8,
    D2/D3 /4 і /5 з cl. Стіна wsm.vmx.pas:105 `shl rdx, 32`. }
  procedure DoShift(Digit: Byte);
  var
    Bits: LongInt;
  begin
    ReadOperand(A);
    ReadComma;
    ReadOperand(B);
    if Failure <> ceNone then
      Exit;
    if IsMemory(A) then
    begin
      if A.Bits = 0 then
      begin
        Fail(ceUnsupported, Node);
        Exit;
      end;
      MemPrefix(A.Bits, Digit, A, False);
      if (B.Kind = aoRegister) and (B.Reg = 1) and (B.Bits = 8) then
      begin
        if A.Bits = 8 then Emit($D2) else Emit($D3);
        MemModRm(Digit, A);
        Exit;
      end;
      if (B.Kind <> aoImmediate) or B.Negative or (B.Value > 255) then
      begin
        Fail(ceUnsupported, Node);
        Exit;
      end;
      if A.Bits = 8 then Emit($C0) else Emit($C1);
      MemModRm(Digit, A);
      Emit(Byte(B.Value));
      Exit;
    end;
    if (A.Kind <> aoRegister) or IsProtected(A) then
    begin
      Fail(ceUnsupported, Node);
      Exit;
    end;
    Bits := A.Bits;
    if Bits = 16 then
      Emit($66);
    AsmRex(Bits = 64, 0, A.Reg, AsmNeedsRex(Bits, A.Reg));
    if (B.Kind = aoRegister) and (B.Reg = 1) and (B.Bits = 8) then
    begin
      if Bits = 8 then Emit($D2) else Emit($D3);
      Emit($C0 or (Digit shl 3) or (A.Reg and 7));
      Exit;
    end;
    if (B.Kind <> aoImmediate) or B.Negative or (B.Value > 255) then
    begin
      Fail(ceUnsupported, Node);
      Exit;
    end;
    if Bits = 8 then Emit($C0) else Emit($C1);
    Emit($C0 or (Digit shl 3) or (A.Reg and 7));
    Emit(Byte(B.Value));
  end;

  { push/pop r64. r15 тут дозволено, хоч він і захищений: генератор лише
    читає його як базу глобальних, а зберегти цю базу навколо чужого коду
    без push/pop r15 нічим (kernel/src/wsm.vmx.pas RunGuest). }
  procedure DoStack(IsPush: Boolean);
  begin
    ReadOperand(A);
    if Failure <> ceNone then
      Exit;
    if (A.Kind <> aoRegister) or (A.Bits <> 64) or
       (IsProtected(A) and (A.Reg <> 15)) then
    begin
      Fail(ceUnsupported, Node);
      Exit;
    end;
    if A.Reg >= 8 then
      Emit($41);
    if IsPush then Emit($50 + (A.Reg and 7)) else Emit($58 + (A.Reg and 7));
  end;

  { Умовний перехід на @мітку (rel32); мітка може бути й далі в тексті. }
  procedure DoJcc(Condition: Byte);
  begin
    Tok := LexerNext(Lex);
    Next := LexerNext(Lex);
    if (Tok.Kind <> tkAt) or (Next.Kind <> tkIdentifier) or
       (FixCount >= MaxAsmFixups) then
      Fail(ceUnsupported, Node)
    else
    begin
      Emit2($0F, Condition);
      FixLabel[FixCount] := TokOffset(Next) * 256 + Next.Length;
      FixPosition[FixCount] := Size;
      Inc(FixCount);
      EmitNumber(0, 4);
    end;
  end;

  { movzx reg, reg8|reg16 (на 16/32/64 біт). }
  procedure DoMovzx;
  begin
    ReadOperand(A);
    ReadComma;
    ReadOperand(B);
    if Failure <> ceNone then
      Exit;
    if (A.Kind = aoRegister) and IsMemory(B) and (B.Bits in [8, 16]) and
       (A.Bits > B.Bits) and not IsProtected(A) then
    begin
      MemPrefix(A.Bits, A.Reg, B, False);
      Emit($0F);
      if B.Bits = 8 then Emit($B6) else Emit($B7);
      MemModRm(A.Reg, B);
      Exit;
    end;
    if (A.Kind <> aoRegister) or (B.Kind <> aoRegister) or (A.Bits <= B.Bits) or
       not (B.Bits in [8, 16]) or IsProtected(A) then
    begin
      Fail(ceUnsupported, Node);
      Exit;
    end;
    if A.Bits = 16 then
      Emit($66);
    AsmRex(A.Bits = 64, A.Reg, B.Reg, AsmNeedsRex(B.Bits, B.Reg));
    Emit($0F);
    if B.Bits = 8 then Emit($B6) else Emit($B7);
    Emit($C0 or ((A.Reg and 7) shl 3) or (B.Reg and 7));
  end;

  { Адреса змінної чи підпрограми в rax-подібний регістр: lea reg64, [..]. }
  procedure DoLea;
  begin
    ReadOperand(A);
    ReadComma;
    ReadOperand(B);
    if Failure <> ceNone then
      Exit;
    if (A.Kind <> aoRegister) or (A.Bits <> 64) or IsProtected(A) then
    begin
      Fail(ceUnsupported, Node);
      Exit;
    end;
    if IsMemory(B) then
    begin
      MemPrefix(64, A.Reg, B, False);
      Emit($8D);
      MemModRm(A.Reg, B);
    end
    else if B.Kind = aoMemRoutine then
    begin
      AsmRex(True, A.Reg, 0, False);
      Emit($8D);
      Emit(((A.Reg and 7) shl 3) or 5);          { mod 00, rm 101: rip + disp32 }
      if B.Routine >= 0 then
        EmitCallTarget(B.Routine)
      else if FixCount >= MaxAsmFixups then
        Fail(ceUnsupported, Node)
      else
      begin
        FixLabel[FixCount] := LongInt(B.Value);
        FixPosition[FixCount] := Size;
        Inc(FixCount);
        EmitNumber(0, 4);
      end;
    end
    else
      Fail(ceUnsupported, Node);
  end;

  { lidt/lgdt [reg] або [змінна]. }
  procedure DoDescriptorTable(Digit: Byte);
  begin
    ReadOperand(A);
    if Failure <> ceNone then
      Exit;
    if IsMemory(A) then
    begin
      MemPrefix(32, Digit, A, False);
      Emit2($0F, $01);
      MemModRm(Digit, A);
    end
    else
      Fail(ceUnsupported, Node);
  end;

  { vmxon, vmclear, vmptrld: 0F C7 /6, різняться лише префіксом. Префікс 0
    означає "без префікса". }
  procedure DoVmxPointer(Prefix: Byte);
  begin
    ReadOperand(A);
    if Failure <> ceNone then
      Exit;
    if IsMemory(A) then
    begin
      if Prefix <> 0 then
        Emit(Prefix);
      MemPrefix(32, 6, A, False);
      Emit2($0F, $C7);
      MemModRm(6, A);
    end
    else
      Fail(ceUnsupported, Node);
  end;

  { ltr ax і seta al: один регістр з молодших, без REX. }
  procedure DoRegister(Opcode, Digit: Byte; Bits, Limit: LongInt);
  begin
    ReadOperand(A);
    if Failure <> ceNone then
      Exit;
    if (A.Kind = aoRegister) and (A.Bits = Bits) and (A.Reg < Limit) then
      Emit3($0F, Opcode, $C0 or (Digit shl 3) or A.Reg)
    else
      Fail(ceUnsupported, Node);
  end;

  { db: кожне число від 0 до 255 стає байтом коду. }
  procedure DoBytes;
  var
    Save: TLexer;
    Next_: TToken;
  begin
    repeat
      ReadOperand(A);
      if Failure <> ceNone then
        Exit;
      if (A.Kind <> aoImmediate) or A.Negative or (A.Value > 255) then
      begin
        Fail(ceUnsupported, Node);
        Exit;
      end;
      Emit(Byte(A.Value));
      Save := Lex;
      Next_ := LexerNext(Lex);
      if Next_.Kind <> tkComma then
      begin
        Lex := Save;
        Exit;
      end;
    until False;
  end;

  { call/jmp на раніше оголошену підпрограму. }
  procedure DoRoutineTransfer(Opcode: Byte);
  var
    Routine: LongInt;
  begin
    Routine := FindRoutine(TokOffset(Tok), Tok.Length);
    if Routine < 0 then
      Fail(ceUnknownName, Node)
    else
    begin
      Emit(Opcode);
      EmitCallTarget(Routine);
    end;
  end;

  procedure DoMove;
  var
    Bits: LongInt;
  begin
    ReadOperand(A);
    ReadComma;
    ReadOperand(B);
    if Failure <> ceNone then
      Exit;
    if IsMemory(A) or IsMemory(B) then
    begin
      DoMoveMemory;
      Exit;
    end;
    { mov r64, crN: 0F 20 /r. }
    if B.Kind = aoControl then
    begin
      if (A.Kind <> aoRegister) or (A.Bits <> 64) or IsProtected(A) then
      begin
        Fail(ceUnsupported, Node);
        Exit;
      end;
      if A.Reg >= 8 then
        Emit($41);
      Emit2($0F, $20);
      Emit($C0 or (B.Reg shl 3) or (A.Reg and 7));
      Exit;
    end;
    { mov crN, r64: 0F 22 /r - зворотний бік того самого: crN у полі /r,
      джерело в r/m. Дзеркало kernel/src/wsm.vmx.pas:138 `mov cr0, rdi`
      і :143 `mov cr4, rdi`. Виконується лише з кільця 0. }
    if A.Kind = aoControl then
    begin
      if (B.Kind <> aoRegister) or (B.Bits <> 64) then
      begin
        Fail(ceUnsupported, Node);
        Exit;
      end;
      if B.Reg >= 8 then
        Emit($41);
      Emit2($0F, $22);
      Emit($C0 or (A.Reg shl 3) or (B.Reg and 7));
      Exit;
    end;
    { mov sreg, r16: 8E /r. У cs писати не можна - це не інструкція. }
    if A.Kind = aoSegment then
    begin
      if (B.Kind <> aoRegister) or (B.Bits <> 16) or (A.Reg = 1) then
      begin
        Fail(ceUnsupported, Node);
        Exit;
      end;
      Emit($8E);
      Emit($C0 or ((A.Reg and 7) shl 3) or (B.Reg and 7));
      Exit;
    end;
    { mov r16, sreg: 66 8C /r - так читають cs у wsm.kernel_irq.pas. }
    if B.Kind = aoSegment then
    begin
      if (A.Kind <> aoRegister) or (A.Bits <> 16) or IsProtected(A) then
      begin
        Fail(ceUnsupported, Node);
        Exit;
      end;
      Emit($66);
      Emit($8C);
      Emit($C0 or ((B.Reg and 7) shl 3) or (A.Reg and 7));
      Exit;
    end;
    if A.Kind = aoRegister then
    begin
      Bits := A.Bits;
      if IsProtected(A) then
      begin
        Fail(ceUnsupported, Node);
        Exit;
      end;
      case B.Kind of
        aoImmediate:
          begin
            if ((Bits = 8) and (B.Value > $FF)) or
               ((Bits = 16) and (B.Value > $FFFF)) or
               ((Bits = 32) and (B.Value > $FFFFFFFF)) then
            begin
              Fail(ceNumberRange, Node);
              Exit;
            end;
            if Bits = 16 then
              Emit($66);
            AsmRex(Bits = 64, 0, A.Reg, AsmNeedsRex(Bits, A.Reg));
            if Bits = 8 then
              Emit($B0 + (A.Reg and 7))
            else
              Emit($B8 + (A.Reg and 7));
            EmitNumber(B.Value, Bits div 8);
          end;
        aoRegister:
          begin
            if B.Bits <> Bits then
            begin
              Fail(ceTypeMismatch, Node);
              Exit;
            end;
            if Bits = 16 then
              Emit($66);
            AsmRex(Bits = 64, B.Reg, A.Reg,
              AsmNeedsRex(Bits, A.Reg) or AsmNeedsRex(Bits, B.Reg));
            if Bits = 8 then Emit($88) else Emit($89);
            Emit($C0 or ((B.Reg and 7) shl 3) or (A.Reg and 7));
          end;
        aoVariable:
          begin
            if B.Bits <> Bits then
              Fail(ceTypeMismatch, Node)
            else
              Memory(B, A.Reg, True);
          end;
      else
        Fail(ceUnsupported, Node);
      end;
    end
    else if (A.Kind = aoVariable) and (B.Kind = aoRegister) then
    begin
      if A.Bits <> B.Bits then
        Fail(ceTypeMismatch, Node)
      else
        Memory(A, B.Reg, False);
    end
    else
      Fail(ceUnsupported, Node);
  end;

  { out порт, al|ax|eax; in al|ax|eax, порт. Порт - dx або байтова стала. }
  procedure DoPort(IsOut: Boolean);
  var
    Port, Data: TAsmOperand;
    Op: Byte;
  begin
    if IsOut then
    begin
      ReadOperand(Port);
      ReadComma;
      ReadOperand(Data);
    end
    else
    begin
      ReadOperand(Data);
      ReadComma;
      ReadOperand(Port);
    end;
    if Failure <> ceNone then
      Exit;
    if (Data.Kind <> aoRegister) or (Data.Reg <> 0) or (Data.Bits = 64) or
       not (((Port.Kind = aoRegister) and (Port.Reg = 2) and
             (Port.Bits = 16)) or
            ((Port.Kind = aoImmediate) and (Port.Value <= $FF))) then
    begin
      Fail(ceUnsupported, Node);
      Exit;
    end;
    if Data.Bits = 16 then
      Emit($66);
    if Port.Kind = aoRegister then
    begin
      if IsOut then Op := $EE else Op := $EC;
      if Data.Bits <> 8 then
        Inc(Op);
      Emit(Op);
    end
    else
    begin
      if IsOut then Op := $E6 else Op := $E4;
      if Data.Bits <> 8 then
        Inc(Op);
      Emit(Op);
      Emit(Byte(Port.Value));
    end;
  end;

begin
  Base := Tree^.Nodes[Node].StartOffset;
  { AT&T-блок кодуємо з його Intel-запису: в ньому лише регістри, числа й
    мітки, тож підміна Text не чіпає жодного імені Pascal. }
  SourceText := Text;
  SourceLength := TextLength;
  if AttModeAt(Text, Base) then
  begin
    I := AttToIntel(Text + Base, TextLength - Base, @AttText[0],
      SizeOf(AttText));
    if I < 0 then
    begin
      Fail(ceUnsupported, Node);
      Exit;
    end;
    Text := @AttText[0];
    TextLength := I;
    Base := 0;
  end;
  LexerInit(Lex, Text + Base, TextLength - Base);
  LabelCount := 0;
  FixCount := 0;
  Tok := LexerNext(Lex);                 { asm }
  Done := False;
  while (not Done) and (Failure = ceNone) do
  begin
    Tok := LexerNext(Lex);
    if Tok.Kind = tkEnd then
      Done := True
    else if (Tok.Kind = tkEof) or (Tok.Kind = tkInvalid) then
      Fail(ceUnsupported, Node)
    else if Tok.Kind = tkAt then
    begin
      Tok := LexerNext(Lex);
      Next := LexerNext(Lex);
      if (Tok.Kind <> tkIdentifier) or (Next.Kind <> tkColon) or
         (LabelCount >= MaxAsmLabels) or
         (FindLabel(TokOffset(Tok), Tok.Length) >= 0) then
        Fail(ceDuplicateName, Node)
      else
      begin
        LabelOffset[LabelCount] := TokOffset(Tok);
        LabelLength[LabelCount] := Tok.Length;
        LabelPosition[LabelCount] := Size;
        Inc(LabelCount);
      end;
    end
    else if Mnemonic(Tok, 'jmp') then
    begin
      Tok := LexerNext(Lex);
      if Tok.Kind <> tkIdentifier then
        Next := LexerNext(Lex);
      if Tok.Kind = tkIdentifier then
        DoRoutineTransfer($E9)
      else if (Tok.Kind <> tkAt) or (Next.Kind <> tkIdentifier) or
         (FixCount >= MaxAsmFixups) then
        Fail(ceUnsupported, Node)
      else
      begin
        Emit($E9);
        { Мітки ще не всі відомі: запам'ятовуємо ім'я за зсувом. }
        FixLabel[FixCount] := TokOffset(Next) * 256 + Next.Length;
        FixPosition[FixCount] := Size;
        Inc(FixCount);
        EmitNumber(0, 4);
      end;
    end
    else if Mnemonic(Tok, 'mov') then
      DoMove
    else if Mnemonic(Tok, 'xor') then DoAlu(6, $30)
    else if Mnemonic(Tok, 'add') then DoAlu(0, $00)
    else if Mnemonic(Tok, 'or') then DoAlu(1, $08)
    else if Mnemonic(Tok, 'and') then DoAlu(4, $20)
    else if Mnemonic(Tok, 'sub') then DoAlu(5, $28)
    else if Mnemonic(Tok, 'cmp') then DoAlu(7, $38)
    else if Mnemonic(Tok, 'test') then DoTest(False)
    else if Mnemonic(Tok, 'xchg') then DoTest(True)
    else if Mnemonic(Tok, 'lock') then Emit($F0)
    else if Mnemonic(Tok, 'inc') then DoUnary($FE, $FF, 0)
    else if Mnemonic(Tok, 'dec') then DoUnary($FE, $FF, 1)
    else if Mnemonic(Tok, 'not') then DoUnary($F6, $F7, 2)
    else if Mnemonic(Tok, 'neg') then DoUnary($F6, $F7, 3)
    else if Mnemonic(Tok, 'shl') then DoShift(4)
    else if Mnemonic(Tok, 'shr') then DoShift(5)
    else if Mnemonic(Tok, 'push') then DoStack(True)
    else if Mnemonic(Tok, 'pop') then DoStack(False)
    else if Mnemonic(Tok, 'pushfq') then Emit($9C)
    else if Mnemonic(Tok, 'popfq') then Emit($9D)
    else if Mnemonic(Tok, 'movzx') then DoMovzx
    else if Mnemonic(Tok, 'lea') then DoLea
    else if Mnemonic(Tok, 'lidt') then DoDescriptorTable(3)
    else if Mnemonic(Tok, 'lgdt') then DoDescriptorTable(2)
    else if Mnemonic(Tok, 'db') then DoBytes
    else if Mnemonic(Tok, 'sgdt') then DoDescriptorTable(0)
    else if Mnemonic(Tok, 'sidt') then DoDescriptorTable(1)
    else if Mnemonic(Tok, 'ltr') then DoRegister($00, 3, 16, 8)
    else if Mnemonic(Tok, 'seta') then DoRegister($97, 0, 8, 4)
    else if Mnemonic(Tok, 'vmxon') then DoVmxPointer($F3)
    else if Mnemonic(Tok, 'vmclear') then DoVmxPointer($66)
    else if Mnemonic(Tok, 'vmptrld') then DoVmxPointer(0)
    else if Mnemonic(Tok, 'je') or Mnemonic(Tok, 'jz') then DoJcc($84)
    else if Mnemonic(Tok, 'jne') or Mnemonic(Tok, 'jnz') then DoJcc($85)
    else if Mnemonic(Tok, 'jb') or Mnemonic(Tok, 'jc') then DoJcc($82)
    else if Mnemonic(Tok, 'jae') or Mnemonic(Tok, 'jnc') then DoJcc($83)
    else if Mnemonic(Tok, 'jbe') then DoJcc($86)
    else if Mnemonic(Tok, 'ja') then DoJcc($87)
    else if Mnemonic(Tok, 'jl') then DoJcc($8C)
    else if Mnemonic(Tok, 'jge') then DoJcc($8D)
    else if Mnemonic(Tok, 'jle') then DoJcc($8E)
    else if Mnemonic(Tok, 'jg') then DoJcc($8F)
    else if Mnemonic(Tok, 'js') then DoJcc($88)
    else if Mnemonic(Tok, 'jns') then DoJcc($89)
    else if Mnemonic(Tok, 'call') then
    begin
      Tok := LexerNext(Lex);
      DoRoutineTransfer($E8);
    end
    else if Mnemonic(Tok, 'out') then
      DoPort(True)
    else if Mnemonic(Tok, 'in') then
      DoPort(False)
    else if Mnemonic(Tok, 'cli') then Emit($FA)
    else if Mnemonic(Tok, 'sti') then Emit($FB)
    else if Mnemonic(Tok, 'hlt') then Emit($F4)
    else if Mnemonic(Tok, 'pause') then Emit2($F3, $90)
    else if Mnemonic(Tok, 'cld') then Emit($FC)
    else if Mnemonic(Tok, 'mfence') then Emit3($0F, $AE, $F0)
    else if Mnemonic(Tok, 'cpuid') then Emit2($0F, $A2)
    else if Mnemonic(Tok, 'xgetbv') then Emit3($0F, $01, $D0)
    else if Mnemonic(Tok, 'rdtsc') then Emit2($0F, $31)
    else if Mnemonic(Tok, 'rdtscp') then Emit3($0F, $01, $F9)
    else if Mnemonic(Tok, 'syscall') then Emit2($0F, $05)
    else if Mnemonic(Tok, 'rdmsr') then Emit2($0F, $32)
    else if Mnemonic(Tok, 'wrmsr') then Emit2($0F, $30)
    else if Mnemonic(Tok, 'wbinvd') then Emit2($0F, $09)
    else if Mnemonic(Tok, 'vmlaunch') then Emit3($0F, $01, $C2)
    else if Mnemonic(Tok, 'vmresume') then Emit3($0F, $01, $C3)
    else if Mnemonic(Tok, 'vmxoff') then Emit3($0F, $01, $C4)
    else if Mnemonic(Tok, 'ret') and NoFrame then Emit($C3)
    else if Mnemonic(Tok, 'iretq') and NoFrame then Emit2($48, $CF)
    else
      Fail(ceUnsupported, Node);
    { Інструкція скінчилася: від цього місця рахується rip-зсув поля
      disp32, яке щойно випустив MemModRm (безпосередній операнд уже позаду). }
    if RipFixPending >= 0 then
    begin
      RipFixEnd[RipFixPending] := Size;
      RipFixPending := -1;
    end;
  end;
  I := 0;
  while (Failure = ceNone) and (I < FixCount) do
  begin
    Index := FindLabel(FixLabel[I] div 256, FixLabel[I] mod 256);
    if Index < 0 then
      Fail(ceUnknownName, Node)
    else
      Patch(FixPosition[I], LabelPosition[Index] - (FixPosition[I] + 4));
    Inc(I);
  end;
  Text := SourceText;
  TextLength := SourceLength;
end;
