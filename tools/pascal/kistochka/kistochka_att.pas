{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$mode objfpc}{$H-}{$CODEPAGE UTF8}
unit kistochka_att;

{ Асемблер AT&T: блок asm..end переписується в Intel-текст, який далі кодує
  той самий вбудований асемблер. Профіль вузький і відповідає тому, що є в
  ядрі: регістри, числа, пам'ять (зсув(%reg)) і локальні мітки .Lім'я.
  Усе інше - відмова, а не здогад. }

interface

{ Чи діє в позиції Position директива асемблера att (остання перед нею). }
function AttModeAt(Source: PChar; Position: LongInt): Boolean;

{ Скинути кеш останнього пошуку AttModeAt. Викликати, коли змінюється
  джерело (новий модуль), щоб кеш не перейшов на чужий текст. }
procedure AttResetCache;

{ Src починається зі слова asm. Повертає довжину Intel-тексту в Dst
  (asm .. end) або -1, коли блок поза профілем. }
function AttToIntel(Src: PChar; SrcLength: LongInt; Dst: PChar;
  DstMax: LongInt): LongInt;

implementation

const
  MaxWord = 31;
  MaxOperand = 63;

type
  TWord = array[0..MaxWord] of Char;
  TOperand = array[0..MaxOperand] of Char;

function Lower(C: Char): Char; inline;
begin
  if (C >= 'A') and (C <= 'Z') then
    Lower := Chr(Ord(C) + 32)
  else
    Lower := C;
end;

function IsNameChar(C: Char): Boolean;
begin
  IsNameChar := ((C >= 'a') and (C <= 'z')) or ((C >= 'A') and (C <= 'Z')) or
    ((C >= '0') and (C <= '9')) or (C = '_');
end;

var
  { Кеш останнього пошуку AttModeAt у межах одного джерела. Профіль
    callgrind на повному прогоні wsm.kernel_irq: AttModeAt - 15 % усіх
    інструкцій (58 викликів). Кожен виклик сканував текст назад до
    початку файлу, тож 58 блоків asm давали 58 однакових проходів по
    тих самих байтах. Тепер пам'ятаємо межу CachePosition (Position - 14)
    і знайдену директиву CacheFound: наступний виклик із більшою позицією
    догортає лише новий проміжок, а якщо там нічого немає - повертає той
    самий CacheFound. Виклик із меншою позицією робить повний скан, як і
    раніше. Відповідь та сама: CacheFound - це рівно остання директива
    asmmode з початком <= CachePosition, або -1, якщо її немає. }
  CacheSource: PChar = nil;
  CachePosition: LongInt = -1;
  CacheFound: LongInt = -1;

procedure AttResetCache;
begin
  CacheSource := nil;
  CachePosition := -1;
  CacheFound := -1;
end;

function AttModeAt(Source: PChar; Position: LongInt): Boolean;
var
  I, K, T, LowerBound: LongInt;
  Mark: PChar;
  Same, FullScan: Boolean;
begin
  AttModeAt := False;
  Mark := '{$asmmode ';
  T := Position - 14;
  if T < 0 then
    Exit;
  if Source <> CacheSource then
  begin
    CacheSource := Source;
    CachePosition := -1;
    CacheFound := -1;
  end;
  { Другий байт перевіряється один раз (усі директиви починаються з
    дужки й знака $), цикл K := 2..9 виходить на першому розходженні, а
    Lower вбудовано: для звичайного коментаря цикл не виконується зовсім.
    Набір кандидатів, їх порядок і результат ті самі. }
  if (CachePosition >= 0) and (T >= CachePosition) then
  begin
    LowerBound := CachePosition + 1;
    FullScan := False;
  end
  else
  begin
    LowerBound := 0;
    FullScan := True;
  end;
  I := T;
  while I >= LowerBound do
  begin
    if Source[I] = '{' then
    begin
      if Source[I + 1] = '$' then
      begin
        Same := True;
        for K := 2 to 9 do
          if Lower(Source[I + K]) <> Mark[K] then
          begin
            Same := False;
            Break;
          end;
        if Same then
        begin
          CacheFound := I;
          CachePosition := T;
          AttModeAt := Lower(Source[I + 10]) = 'a';
          Exit;
        end;
      end;
    end;
    I := I - 1;
  end;
  { У новому проміжку нічого не знайшлося: відповідь та сама, що й на
    попередньому запиті. Повний скан меншої позиції, навпаки, міг не
    знайти нічого там, де раніше щось було, тож скидає CacheFound. }
  if FullScan then
    CacheFound := -1;
  CachePosition := T;
  if CacheFound >= 0 then
    AttModeAt := Lower(Source[CacheFound + 10]) = 'a';
end;

function Equal(var A: TWord; B: PChar): Boolean;
var
  I: LongInt;
begin
  I := 0;
  while (A[I] <> #0) and (A[I] = B[I]) do
    I := I + 1;
  Equal := A[I] = B[I];
end;

{ Розрядність регістра за іменем; 0 - не регістр загального призначення. }
function RegisterBits(var Name: TOperand): LongInt;
var
  N: LongInt;
  Last: Char;
begin
  N := 0;
  while Name[N] <> #0 do
    N := N + 1;
  RegisterBits := 0;
  if N < 2 then
    Exit;
  Last := Name[N - 1];
  if (Name[0] = 'c') and (Name[1] = 'r') then
    RegisterBits := 64
  else if (Name[0] = 'r') and (Name[1] >= '0') and (Name[1] <= '9') then
  begin
    if Last = 'd' then RegisterBits := 32
    else if Last = 'w' then RegisterBits := 16
    else if Last = 'b' then RegisterBits := 8
    else RegisterBits := 64;
  end
  else if Name[0] = 'r' then
    RegisterBits := 64
  else if Name[0] = 'e' then
    RegisterBits := 32
  else if (Last = 'l') or ((Last = 'h') and (N = 2)) then
    RegisterBits := 8
  else
    RegisterBits := 16;
end;

function AttToIntel(Src: PChar; SrcLength: LongInt; Dst: PChar;
  DstMax: LongInt): LongInt;
var
  At, Size: LongInt;
  Failed, Finished: Boolean;
  Name: TWord;
  Intel: PChar;
  { Розрядність за суфіксом: 0 - суфікса нема. SourceBits - для movz. }
  Bits, SourceBits, Operands: LongInt;
  First, Second: TOperand;
  FirstMemory, SecondMemory: Boolean;

  function Peek(Ahead: LongInt): Char;
  begin
    if At + Ahead < SrcLength then
      Peek := Src[At + Ahead]
    else
      Peek := #0;
  end;

  procedure Put(C: Char);
  begin
    if Size < DstMax - 1 then
    begin
      Dst[Size] := C;
      Size := Size + 1;
    end
    else
      Failed := True;
  end;

  procedure PutText(Text: PChar);
  var
    I: LongInt;
  begin
    I := 0;
    while Text[I] <> #0 do
    begin
      Put(Text[I]);
      I := I + 1;
    end;
  end;

  { Пробіли й коментарі в межах рядка. }
  procedure SkipBlank;
  var
    Depth: LongInt;
    More: Boolean;
  begin
    More := True;
    while More do
    begin
      More := False;
      if (Peek(0) = ' ') or (Peek(0) = #9) or (Peek(0) = #13) then
      begin
        At := At + 1;
        More := True;
      end
      else if (Peek(0) = '/') and (Peek(1) = '/') then
      begin
        while (At < SrcLength) and (Peek(0) <> #10) do
          At := At + 1;
      end
      else if Peek(0) = '{' then
      begin
        Depth := 0;
        repeat
          if Peek(0) = '{' then Depth := Depth + 1;
          if Peek(0) = '}' then Depth := Depth - 1;
          At := At + 1;
        until (Depth = 0) or (At >= SrcLength);
        More := True;
      end;
    end;
  end;

  procedure ReadName(var Into: TWord);
  var
    N: LongInt;
  begin
    N := 0;
    while IsNameChar(Peek(0)) and (N < MaxWord) do
    begin
      Into[N] := Lower(Peek(0));
      N := N + 1;
      At := At + 1;
    end;
    Into[N] := #0;
  end;

  { Один операнд AT&T у вигляді Intel: регістр, число, [пам'ять] або @мітка. }
  procedure ReadOperand(var Into: TOperand; var Memory: Boolean);
  var
    N: LongInt;
    Displacement: TOperand;
    D, I: LongInt;

    procedure Add(C: Char);
    begin
      if N < MaxOperand then
      begin
        Into[N] := C;
        N := N + 1;
      end
      else
        Failed := True;
    end;

    procedure AddName;
    begin
      if not IsNameChar(Peek(0)) then
        Failed := True;
      while IsNameChar(Peek(0)) and not Failed do
      begin
        Add(Lower(Peek(0)));
        At := At + 1;
      end;
    end;

    { Число: десяткове або 0x.. (у Intel-тексті - $..). }
    procedure AddNumber;
    begin
      if Peek(0) = '-' then
      begin
        Add('-');
        At := At + 1;
      end;
      if (Peek(0) = '0') and (Lower(Peek(1)) = 'x') then
      begin
        Add('$');
        At := At + 2;
      end;
      AddName;
    end;

  begin
    N := 0;
    Memory := False;
    SkipBlank;
    if Peek(0) = '%' then
    begin
      At := At + 1;
      AddName;
    end
    else if Peek(0) = '$' then
    begin
      At := At + 1;
      AddNumber;
    end
    else if (Peek(0) = '.') and (Peek(1) = 'L') then
    begin
      At := At + 1;
      Add('@');
      AddName;
    end
    else
    begin
      D := 0;
      if Peek(0) <> '(' then
      begin
        AddNumber;
        for I := 0 to N - 1 do
          Displacement[I] := Into[I];
        D := N;
        N := 0;
      end;
      if (Peek(0) <> '(') or (Peek(1) <> '%') then
        Failed := True
      else
      begin
        At := At + 2;
        Memory := True;
        Add('[');
        AddName;
        if (D > 0) and not ((D = 1) and (Displacement[0] = '0')) then
        begin
          if Displacement[0] <> '-' then
            Add('+');
          for I := 0 to D - 1 do
            Add(Displacement[I]);
        end;
        Add(']');
        if Peek(0) = ')' then
          At := At + 1
        else
          Failed := True;
      end;
    end;
    Into[N] := #0;
    SkipBlank;
  end;

  function Sized(Stem, Target: PChar; Suffixes: PChar): Boolean;
  var
    I, K: LongInt;
  begin
    Sized := False;
    I := 0;
    while (Stem[I] <> #0) and (Name[I] = Stem[I]) do
      I := I + 1;
    if (Stem[I] <> #0) or (Name[I] = #0) or (Name[I + 1] <> #0) then
      Exit;
    K := 0;
    while (Suffixes[K] <> #0) and (Suffixes[K] <> Name[I]) do
      K := K + 1;
    if Suffixes[K] = #0 then
      Exit;
    if Name[I] = 'b' then Bits := 8
    else if Name[I] = 'w' then Bits := 16
    else if Name[I] = 'l' then Bits := 32
    else Bits := 64;
    Intel := Target;
    Sized := True;
  end;

  function Plain(Source, Target: PChar; Count: LongInt): Boolean;
  begin
    Plain := False;
    if Equal(Name, Source) then
    begin
      Intel := Target;
      Operands := Count;
      Plain := True;
    end;
  end;

  procedure Lookup;
  begin
    Intel := nil;
    Bits := 0;
    SourceBits := 0;
    Operands := 2;
    if Plain('cli', 'cli', 0) or Plain('sti', 'sti', 0) or
       Plain('ret', 'ret', 0) or Plain('hlt', 'hlt', 0) or
       Plain('pause', 'pause', 0) or Plain('cld', 'cld', 0) or
       Plain('lock', 'lock', 0) or Plain('pushfq', 'pushfq', 0) or
       Plain('popfq', 'popfq', 0) or Plain('cpuid', 'cpuid', 0) or
       Plain('rdtsc', 'rdtsc', 0) or Plain('mfence', 'mfence', 0) then
      Exit;
    if Plain('jmp', 'jmp', 1) or Plain('jz', 'jz', 1) or
       Plain('je', 'je', 1) or Plain('jnz', 'jnz', 1) or
       Plain('jne', 'jne', 1) or Plain('jc', 'jc', 1) or
       Plain('jnc', 'jnc', 1) then
      Exit;
    if Plain('movzbl', 'movzx', 2) then
    begin
      Bits := 32;
      SourceBits := 8;
    end
    else if Plain('movzwl', 'movzx', 2) then
    begin
      Bits := 32;
      SourceBits := 16;
    end
    else if Sized('mov', 'mov', 'bwlq') or Sized('xor', 'xor', 'bwlq') or
            Sized('and', 'and', 'bwlq') or Sized('or', 'or', 'bwlq') or
            Sized('add', 'add', 'bwlq') or Sized('sub', 'sub', 'bwlq') or
            Sized('cmp', 'cmp', 'bwlq') or Sized('test', 'test', 'bwlq') or
            Sized('xchg', 'xchg', 'bwlq') or Sized('in', 'in', 'bwl') or
            Sized('out', 'out', 'bwl') then
      Operands := 2
    else if Sized('push', 'push', 'q') or Sized('pop', 'pop', 'q') then
      Operands := 1;
  end;

  procedure PutOperand(var Operand: TOperand; Memory: Boolean; Width: LongInt);
  var
    Register: LongInt;
    IsPort: Boolean;
  begin
    if Memory then
    begin
      if Width = 8 then PutText('byte ptr ')
      else if Width = 16 then PutText('word ptr ')
      else if Width = 32 then PutText('dword ptr ')
      else if Width = 64 then PutText('qword ptr ');
    end
    else if (Operand[0] >= 'a') and (Operand[0] <= 'z') and (Width <> 0) then
    begin
      { Суфікс мусить збігатися з регістром, як у FPC. Порт dx у in/out -
        виняток: суфікс там описує дані. }
      Register := RegisterBits(Operand);
      IsPort := ((Intel[0] = 'i') or (Intel[0] = 'o')) and (Operand[0] = 'd') and
        (Operand[1] = 'x') and (Operand[2] = #0);
      if (Register <> Width) and not IsPort and
         not ((Operand[0] = 'c') and (Operand[1] = 'r')) then
        Failed := True;
    end;
    PutText(@Operand[0]);
  end;

  procedure Instruction;
  var
    Width: LongInt;
  begin
    Lookup;
    if Intel = nil then
    begin
      Failed := True;
      Exit;
    end;
    SkipBlank;
    PutText(Intel);
    if Operands = 1 then
    begin
      Put(' ');
      ReadOperand(First, FirstMemory);
      { Перехід - лише на локальну мітку. }
      if (Intel[0] = 'j') and (First[0] <> '@') then
        Failed := True;
      PutOperand(First, FirstMemory, Bits);
    end
    else if Operands = 2 then
    begin
      ReadOperand(First, FirstMemory);
      if Peek(0) <> ',' then
      begin
        Failed := True;
        Exit;
      end;
      At := At + 1;
      ReadOperand(Second, SecondMemory);
      Width := Bits;
      if SourceBits <> 0 then
        Width := SourceBits;
      Put(' ');
      PutOperand(Second, SecondMemory, Bits);
      PutText(', ');
      PutOperand(First, FirstMemory, Width);
    end;
    Put(#10);
  end;

begin
  At := 3;                              { asm }
  Size := 0;
  Failed := False;
  Finished := False;
  PutText('asm');
  Put(#10);
  while not Failed and not Finished do
  begin
    SkipBlank;
    if At >= SrcLength then
      Failed := True
    else if (Peek(0) = #10) or (Peek(0) = ';') then
      At := At + 1
    else if (Peek(0) = '.') and (Peek(1) = 'L') then
    begin
      At := At + 1;
      ReadName(Name);
      if Peek(0) <> ':' then
        Failed := True
      else
      begin
        At := At + 1;
        Put('@');
        PutText(@Name[0]);
        Put(':');
        Put(#10);
      end;
    end
    else if IsNameChar(Peek(0)) then
    begin
      ReadName(Name);
      if Equal(Name, 'end') then
        Finished := True
      else
      begin
        Instruction;
        SkipBlank;
        if not ((Peek(0) = #10) or (Peek(0) = ';') or
           Equal(Name, 'lock') or (Lower(Peek(0)) = 'e')) then
          Failed := True;
      end;
    end
    else
      Failed := True;
  end;
  PutText('end');
  Dst[Size] := #0;
  if Failed then
    AttToIntel := -1
  else
    AttToIntel := Size;
end;

end.
