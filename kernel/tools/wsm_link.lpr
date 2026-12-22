{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  Компонувальник ядра «Вишні», замість ld з linker.ld:

    wsm_link ВИХІД link.res      (з link.res беруться лише рядки з об'єктами .o)
    wsm_link --efi ВИХІД link.res

  Друга форма складає застосунок UEFI (PE32+) для завантажувача: секції
  .text, .rdata, .data і .reloc, база ImageBase, вхід так само _start.

  Уміє рівно те, що треба цьому ядру, і відмовляє на всьому іншому:
  ELF64 x86-64, релокації 64, PC32, PLT32, 32, 32S; без COMMON, слабких
  символів і груп. Розкладка: .text з 0xffffffff80000000, далі .rodata й
  .bootloader-config, далі .data та .bss, кожен сегмент з межі 4 КіБ. Секції,
  недосяжні з _start і .bootloader-config, відкидаються (як --gc-sections).
  Налагоджувальні секції не переносяться.

  Чому верхня половина адрес: завантажувач бере під GDT тотожне відображення
  фізичного кадру, і ядро з низькими адресами (з великим .bss) накривало його
  (PageAlreadyMapped). Розкладка походить із linker.ld wsm-os-lisp@f5b78005.
}
program wsm_link;

{$mode objfpc}{$H+}{$CODEPAGE UTF8}{$POINTERMATH ON}

uses
  SysUtils, Classes;

const
  KernelBase = QWord($FFFFFFFF80000000);
  ImageBase = QWord($400000);
  Page = 4096;
  FileAlign = 512;

  ShtProgbits = 1;
  ShtSymtab = 2;
  ShtStrtab = 3;
  ShtRela = 4;
  ShtNobits = 8;
  ShtGroup = 17;
  ShfWrite = 1;
  ShfAlloc = 2;
  ShfExec = 4;

  ShnAbs = $FFF1;
  ShnCommon = $FFF2;

  R64 = 1;
  RPc32 = 2;
  RPlt32 = 4;
  R32 = 10;
  R32S = 11;

  { Вихідні секції в порядку linker.ld }
  OutText = 0;
  OutRodata = 1;
  OutConfig = 2;
  OutData = 3;
  OutBss = 4;
  OutNames: array[0..4] of string = ('.text', '.rodata', '.bootloader-config', '.data', '.bss');

type
  TSection = record
    Name: string;
    Kind, Link, Info: LongWord;
    Flags, Offset, Size, Align: QWord;
    Rela: LongInt;          { секція релокацій для цієї, -1 = нема }
    Output: LongInt;        { куди йде, -1 = нікуди }
    Live: Boolean;
    Address: QWord;
  end;

  TSymbol = record
    Name: string;
    Bind, Kind: Byte;
    Section: Word;
    Value: QWord;
  end;

  TObject_ = record
    Path: string;
    Data: TBytes;
    Sections: array of TSection;
    Symbols: array of TSymbol;
  end;

var
  Efi: Boolean = False;
  Base: QWord = KernelBase;
  Fixups: array of QWord;   { (RVA shl 4) or тип — для .reloc }
  FixupCount: LongInt = 0;
  Objects: array of TObject_;
  Globals: TStringList;          { назва -> (об'єкт shl 32) or номер символу }
  WorkObj, WorkSec: array of LongInt;
  WorkCount: LongInt = 0;

procedure Fail(const What: string);
begin
  WriteLn(StdErr, 'wsm_link: ', What);
  Halt(1);
end;

function U(const D: TBytes; At: QWord; Bytes: LongInt): QWord;
var
  I: LongInt;
begin
  if (At > QWord(Length(D))) or (QWord(Bytes) > QWord(Length(D)) - At) then
    Fail('об''єкт обірваний');
  Result := 0;
  for I := Bytes - 1 downto 0 do
    Result := (Result shl 8) or D[At + I];
end;

function Text(const D: TBytes; At: QWord): string;
var
  Stop: QWord;
  S: AnsiString;
begin
  Stop := At;
  while (Stop < QWord(Length(D))) and (D[Stop] <> 0) do
    Inc(Stop);
  SetString(S, PAnsiChar(@D[At]), Stop - At);
  Result := string(S);
end;

procedure LoadObject(var O: TObject_);
var
  F: TFileStream;
  Table, At, NamesAt, Strings, Count: QWord;
  I, N: LongInt;
begin
  F := TFileStream.Create(O.Path, fmOpenRead or fmShareDenyWrite);
  try
    SetLength(O.Data, F.Size);
    F.ReadBuffer(O.Data[0], Length(O.Data));
  finally
    F.Free;
  end;
  if (U(O.Data, 0, 4) <> $464C457F) or (U(O.Data, 4, 1) <> 2) or (U(O.Data, 16, 2) <> 1) or
     (U(O.Data, 18, 2) <> 62) then
    Fail('не переміщуваний ELF64 x86-64: ' + O.Path);
  Table := U(O.Data, $28, 8);
  N := U(O.Data, $3C, 2);
  if (N = 0) or (U(O.Data, $3A, 2) <> 64) then
    Fail('незвична таблиця секцій: ' + O.Path);
  SetLength(O.Sections, N);
  NamesAt := U(O.Data, Table + U(O.Data, $3E, 2) * 64 + 24, 8);
  for I := 0 to N - 1 do
    with O.Sections[I] do
    begin
      At := Table + QWord(I) * 64;
      Name := Text(O.Data, NamesAt + U(O.Data, At, 4));
      Kind := U(O.Data, At + 4, 4);
      Flags := U(O.Data, At + 8, 8);
      Offset := U(O.Data, At + 24, 8);
      Size := U(O.Data, At + 32, 8);
      Link := U(O.Data, At + 40, 4);
      Info := U(O.Data, At + 44, 4);
      Align := U(O.Data, At + 48, 8);
      Rela := -1;
      Output := -1;
      Live := False;
      if Kind = ShtGroup then
        Fail('групи секцій не підтримано: ' + O.Path);
      { налаштування завантажувача не виділювані: лишаються у файлі з адресою 0 }
      if Name = '.bootloader-config' then
        Output := OutConfig
      else if (Flags and ShfAlloc) <> 0 then
      begin
        if (Name = '.text') or (Pos('.text.', Name) = 1) then Output := OutText
        else if (Name = '.rodata') or (Pos('.rodata.', Name) = 1) then Output := OutRodata
        else if (Name = '.data') or (Pos('.data.', Name) = 1) then Output := OutData
        else if (Name = '.bss') or (Pos('.bss.', Name) = 1) then Output := OutBss
        { решту виділюваних секцій кладемо за прапорцями }
        else if (Flags and ShfExec) <> 0 then Output := OutText
        else if Kind = ShtNobits then Output := OutBss
        else if (Flags and ShfWrite) <> 0 then Output := OutData
        else Output := OutRodata;
      end;
    end;
  for I := 0 to N - 1 do
    if (O.Sections[I].Kind = ShtRela) and (O.Sections[I].Info < LongWord(N)) then
      O.Sections[O.Sections[I].Info].Rela := I;
  for I := 0 to N - 1 do
    if O.Sections[I].Kind = ShtSymtab then
    begin
      Strings := O.Sections[O.Sections[I].Link].Offset;
      Count := O.Sections[I].Size div 24;
      SetLength(O.Symbols, Count);
      for At := 0 to Count - 1 do
        with O.Symbols[At] do
        begin
          Table := O.Sections[I].Offset + At * 24;
          Name := Text(O.Data, Strings + U(O.Data, Table, 4));
          Bind := U(O.Data, Table + 4, 1) shr 4;
          Kind := U(O.Data, Table + 4, 1) and $F;
          Section := U(O.Data, Table + 6, 2);
          Value := U(O.Data, Table + 8, 8);
          if Bind > 1 then
            Fail('слабкий або особливий символ ' + Name + ': ' + O.Path);
          if Section = ShnCommon then
            Fail('COMMON не підтримано: ' + Name);
        end;
    end;
end;

procedure ReadList(const Path: string);
var
  L: TStringList;
  I, N: LongInt;
  S: string;
begin
  L := TStringList.Create;
  try
    L.LoadFromFile(Path);
    N := 0;
    for I := 0 to L.Count - 1 do
    begin
      S := Trim(L[I]);
      if (Length(S) > 1) and (S[1] = '"') and (S[Length(S)] = '"') then
        S := Copy(S, 2, Length(S) - 2);
      if (Length(S) > 2) and (Copy(S, Length(S) - 1, 2) = '.o') then
      begin
        SetLength(Objects, N + 1);
        Objects[N].Path := S;
        LoadObject(Objects[N]);
        Inc(N);
      end;
    end;
  finally
    L.Free;
  end;
  if Length(Objects) = 0 then
    Fail('у ' + Path + ' немає об''єктів');
end;

procedure CollectGlobals;
var
  O, S, At: LongInt;
begin
  Globals := TStringList.Create;
  Globals.CaseSensitive := True;
  Globals.UseLocale := False;
  Globals.Sorted := True;
  for O := 0 to High(Objects) do
    for S := 1 to High(Objects[O].Symbols) do
      with Objects[O].Symbols[S] do
        if (Bind = 1) and (Section <> 0) then
        begin
          if Globals.Find(Name, At) then
            Fail('двічі визначено ' + Name);
          Globals.AddObject(Name, TObject(PtrUInt((QWord(O) shl 32) or QWord(S))));
        end;
end;

{ Де визначено символ, на який посилається запис S об'єкта O. }
procedure Resolve(O, S: LongInt; out DefObj, DefSym: LongInt);
var
  At: LongInt;
  Packed_: QWord;
begin
  if (S < 0) or (S > High(Objects[O].Symbols)) then
    Fail('поганий номер символу в ' + Objects[O].Path);
  if Objects[O].Symbols[S].Section <> 0 then
  begin
    DefObj := O;
    DefSym := S;
    Exit;
  end;
  if not Globals.Find(Objects[O].Symbols[S].Name, At) then
    Fail('невизначений символ ' + Objects[O].Symbols[S].Name + ' (з ' + Objects[O].Path + ')');
  Packed_ := QWord(PtrUInt(Pointer(Globals.Objects[At])));
  DefObj := Packed_ shr 32;
  DefSym := Packed_ and $FFFFFFFF;
end;

procedure Mark(O, Sec: LongInt);
begin
  if (Sec <= 0) or (Sec > High(Objects[O].Sections)) then
    Exit;
  with Objects[O].Sections[Sec] do
  begin
    if Live or (Output < 0) then
      Exit;
    Live := True;
  end;
  if WorkCount >= Length(WorkObj) then
  begin
    SetLength(WorkObj, WorkCount * 2 + 1024);
    SetLength(WorkSec, Length(WorkObj));
  end;
  WorkObj[WorkCount] := O;
  WorkSec[WorkCount] := Sec;
  Inc(WorkCount);
end;

procedure CollectLive;
var
  O, Sec, DefObj, DefSym, At: LongInt;
  I, Count, Entry_: QWord;
  Packed_: QWord;
begin
  if not Globals.Find('_start', At) then
    Fail('немає _start');
  Packed_ := QWord(PtrUInt(Pointer(Globals.Objects[At])));
  Mark(Packed_ shr 32, Objects[Packed_ shr 32].Symbols[Packed_ and $FFFFFFFF].Section);
  for O := 0 to High(Objects) do
    for Sec := 0 to High(Objects[O].Sections) do
      if Objects[O].Sections[Sec].Name = '.bootloader-config' then
        Mark(O, Sec);
  while WorkCount > 0 do
  begin
    Dec(WorkCount);
    O := WorkObj[WorkCount];
    At := Objects[O].Sections[WorkSec[WorkCount]].Rela;
    if At < 0 then
      Continue;
    Count := Objects[O].Sections[At].Size div 24;
    I := 0;
    while I < Count do
    begin
      Entry_ := Objects[O].Sections[At].Offset + I * 24;
      Resolve(O, U(Objects[O].Data, Entry_ + 12, 4), DefObj, DefSym);
      Mark(DefObj, Objects[DefObj].Symbols[DefSym].Section);
      Inc(I);
    end;
  end;
end;

function AlignUp(V, A: QWord): QWord;
begin
  if A <= 1 then
    Exit(V);
  Result := (V + A - 1) and not (A - 1);
end;

var
  OutAddr, OutSize: array[0..4] of QWord;

procedure Layout;
var
  K, O, S: LongInt;
  Here: QWord;
begin
  Here := Base;
  for K := 0 to 4 do
  begin
    if K = OutConfig then
    begin
      { поза пам'яттю: адреси від нуля }
      OutAddr[K] := 0;
      OutSize[K] := 0;
      for O := 0 to High(Objects) do
        for S := 0 to High(Objects[O].Sections) do
          with Objects[O].Sections[S] do
            if Live and (Output = OutConfig) then
            begin
              if Rela >= 0 then
                Fail('релокації в .bootloader-config не підтримано');
              Address := OutSize[K];
              Inc(OutSize[K], Size);
            end;
      Continue;
    end;
    Here := AlignUp(Here, Page);
    OutAddr[K] := Here;
    for O := 0 to High(Objects) do
      for S := 0 to High(Objects[O].Sections) do
        with Objects[O].Sections[S] do
          if Live and (Output = K) then
          begin
            Here := AlignUp(Here, Align);
            Address := Here;
            Inc(Here, Size);
          end;
    OutSize[K] := Here - OutAddr[K];
  end;
end;

function SymbolAddress(O, S: LongInt): QWord;
var
  DefObj, DefSym: LongInt;
begin
  Resolve(O, S, DefObj, DefSym);
  with Objects[DefObj].Symbols[DefSym] do
  begin
    if Section = ShnAbs then
      Exit(Value);
    if (Section > High(Objects[DefObj].Sections)) or
       (not Objects[DefObj].Sections[Section].Live) then
      Fail('символ у відкинутій секції: ' + Name);
    Result := Objects[DefObj].Sections[Section].Address + Value;
  end;
end;

var
  Image: TBytes;          { вміст файла }
  FileOff: array[0..4] of QWord;

procedure Put(At: QWord; V: QWord; Bytes: LongInt);
var
  I: LongInt;
begin
  for I := 0 to Bytes - 1 do
  begin
    Image[At + I] := V and $FF;
    V := V shr 8;
  end;
end;

{ Абсолютна адреса в образі UEFI: прошивка має поправити її при завантаженні. }
procedure Fixup(Place: QWord; Kind: Byte; O, Sym: LongInt);
var
  DefObj, DefSym: LongInt;
begin
  Resolve(O, Sym, DefObj, DefSym);
  if Objects[DefObj].Symbols[DefSym].Section = ShnAbs then
    Exit;
  if FixupCount >= Length(Fixups) then
    SetLength(Fixups, FixupCount * 2 + 256);
  Fixups[FixupCount] := ((Place - ImageBase) shl 4) or Kind;
  Inc(FixupCount);
end;

procedure Relocate(O, S: LongInt);
var
  R: LongInt;
  I, Count, Entry_, Where_, Value, Place: QWord;
  Kind, Sym: LongWord;
  Addend, Signed_: Int64;
begin
  R := Objects[O].Sections[S].Rela;
  if R < 0 then
    Exit;
  Count := Objects[O].Sections[R].Size div 24;
  I := 0;
  while I < Count do
  begin
    Entry_ := Objects[O].Sections[R].Offset + I * 24;
    Where_ := U(Objects[O].Data, Entry_, 8);
    Kind := U(Objects[O].Data, Entry_ + 8, 4);
    Sym := U(Objects[O].Data, Entry_ + 12, 4);
    Addend := Int64(U(Objects[O].Data, Entry_ + 16, 8));
    Value := SymbolAddress(O, Sym) + QWord(Addend);
    Place := Objects[O].Sections[S].Address + Where_;
    Where_ := FileOff[Objects[O].Sections[S].Output] +
      (Place - OutAddr[Objects[O].Sections[S].Output]);
    case Kind of
      R64:
        begin
          Put(Where_, Value, 8);
          if Efi then Fixup(Place, 10, O, Sym);
        end;
      RPc32, RPlt32:
        begin
          Signed_ := Int64(Value - Place);
          if (Signed_ < Low(LongInt)) or (Signed_ > High(LongInt)) then
            Fail('PC32 не досягає: ' + Objects[O].Symbols[Sym].Name);
          Put(Where_, QWord(Signed_), 4);
        end;
      R32:
        begin
          if Value > High(LongWord) then
            Fail('R_X86_64_32 не вміщується: ' + Objects[O].Symbols[Sym].Name);
          Put(Where_, Value, 4);
          if Efi then Fixup(Place, 3, O, Sym);
        end;
      R32S:
        begin
          Signed_ := Int64(Value);
          if (Signed_ < Low(LongInt)) or (Signed_ > High(LongInt)) then
            Fail('R_X86_64_32S не вміщується: ' + Objects[O].Symbols[Sym].Name);
          Put(Where_, Value, 4);
          if Efi then Fixup(Place, 3, O, Sym);
        end;
    else
      Fail('невідома релокація ' + IntToStr(Kind) + ' в ' + Objects[O].Path);
    end;
    Inc(I);
  end;
end;

procedure WriteElf(const Path: string);
const
  Headers = 3;
  SectionCount = 9;   { порожня, п'ять вихідних, symtab, strtab, shstrtab }
var
  K, O, S, At: LongInt;
  Here, SymOff, StrOff, ShStrOff, ShOff, Entry_, SymCount: QWord;
  Str, ShStr: AnsiString;
  NameAt: array[0..SectionCount - 1] of LongWord;
  F: TFileStream;

  function AddName(var Table: AnsiString; const Name: string): LongWord;
  begin
    Result := Length(Table);
    Table := Table + AnsiString(Name) + #0;
  end;

  procedure SectionHeader(N: LongInt; Kind: LongWord; Flags, Addr, Offset, Size: QWord;
    Link, Info: LongWord; Align, EntSize: QWord);
  var
    P: QWord;
  begin
    P := ShOff + QWord(N) * 64;
    Put(P, NameAt[N], 4);
    Put(P + 4, Kind, 4);
    Put(P + 8, Flags, 8);
    Put(P + 16, Addr, 8);
    Put(P + 24, Offset, 8);
    Put(P + 32, Size, 8);
    Put(P + 40, Link, 4);
    Put(P + 44, Info, 4);
    Put(P + 48, Align, 8);
    Put(P + 56, EntSize, 8);
  end;

  procedure Segment(N: LongInt; Flags: LongWord; Offset, Addr, FileSize, MemSize: QWord);
  var
    P: QWord;
  begin
    P := 64 + QWord(N) * 56;
    Put(P, 1, 4);              { PT_LOAD }
    Put(P + 4, Flags, 4);
    Put(P + 8, Offset, 8);
    Put(P + 16, Addr, 8);
    Put(P + 24, Addr, 8);
    Put(P + 32, FileSize, 8);
    Put(P + 40, MemSize, 8);
    Put(P + 48, Page, 8);
  end;

begin
  { Файлові зсуви: перший сегмент із 0x1000, далі так само, як адреси. }
  for K := 0 to 4 do
    if K <> OutConfig then
      FileOff[K] := Page + (OutAddr[K] - Base);
  FileOff[OutConfig] := FileOff[OutBss];
  Here := FileOff[OutConfig] + OutSize[OutConfig];

  SymCount := 1 + Globals.Count;
  Str := #0;
  SymOff := AlignUp(Here, 8);
  { назви символів }
  for At := 0 to Globals.Count - 1 do
    AddName(Str, Globals[At]);
  StrOff := SymOff + SymCount * 24;
  ShStr := #0;
  NameAt[0] := 0;
  for K := 0 to 4 do
    NameAt[1 + K] := AddName(ShStr, OutNames[K]);
  NameAt[6] := AddName(ShStr, '.symtab');
  NameAt[7] := AddName(ShStr, '.strtab');
  NameAt[8] := AddName(ShStr, '.shstrtab');
  ShStrOff := StrOff + Length(Str);
  ShOff := AlignUp(ShStrOff + Length(ShStr), 8);
  SetLength(Image, ShOff + SectionCount * 64);
  FillChar(Image[0], Length(Image), 0);

  { вміст; проміжки в коді заповнено int3 }
  if OutSize[OutText] > 0 then
    FillChar(Image[FileOff[OutText]], OutSize[OutText], $CC);
  for O := 0 to High(Objects) do
    for S := 0 to High(Objects[O].Sections) do
      with Objects[O].Sections[S] do
        if Live and (Output <> OutBss) and (Kind <> ShtNobits) and (Size > 0) then
        begin
          if (Offset + Size > QWord(Length(Objects[O].Data))) then
            Fail('секція за межами файла: ' + Objects[O].Path);
          Move(Objects[O].Data[Offset], Image[FileOff[Output] + (Address - OutAddr[Output])], Size);
        end;
  for O := 0 to High(Objects) do
    for S := 0 to High(Objects[O].Sections) do
      if Objects[O].Sections[S].Live then
        Relocate(O, S);

  { символи: лише ті, чиї секції лишилися }
  Here := 1;
  Str := #0;
  for At := 0 to Globals.Count - 1 do
  begin
    O := QWord(PtrUInt(Pointer(Globals.Objects[At]))) shr 32;
    S := QWord(PtrUInt(Pointer(Globals.Objects[At]))) and $FFFFFFFF;
    with Objects[O].Symbols[S] do
    begin
      if (Section = ShnAbs) or (Section > High(Objects[O].Sections)) then
        Continue;
      if not Objects[O].Sections[Section].Live then
        Continue;
      Entry_ := SymOff + Here * 24;
      Put(Entry_, AddName(Str, Name), 4);
      Put(Entry_ + 4, $10 or Kind, 1);
      Put(Entry_ + 6, 1 + Objects[O].Sections[Section].Output, 2);
      Put(Entry_ + 8, Objects[O].Sections[Section].Address + Value, 8);
      Inc(Here);
    end;
  end;
  SymCount := Here;
  Move(Str[1], Image[StrOff], Length(Str));
  Move(ShStr[1], Image[ShStrOff], Length(ShStr));

  { заголовок ELF }
  Put(0, $464C457F, 4);
  Put(4, 2, 1); Put(5, 1, 1); Put(6, 1, 1);
  Put(16, 2, 2);                       { ET_EXEC }
  Put(18, 62, 2);
  Put(20, 1, 4);
  At := 0;
  if not Globals.Find('_start', At) then
    Fail('немає _start');
  O := QWord(PtrUInt(Pointer(Globals.Objects[At]))) shr 32;
  S := QWord(PtrUInt(Pointer(Globals.Objects[At]))) and $FFFFFFFF;
  Put(24, Objects[O].Sections[Objects[O].Symbols[S].Section].Address + Objects[O].Symbols[S].Value, 8);
  Put(32, 64, 8);
  Put(40, ShOff, 8);
  Put(52, 64, 2);
  Put(54, 56, 2); Put(56, Headers, 2);
  Put(58, 64, 2); Put(60, SectionCount, 2); Put(62, SectionCount - 1, 2);

  Segment(0, 5, FileOff[OutText], OutAddr[OutText], OutSize[OutText], OutSize[OutText]);
  Segment(1, 4, FileOff[OutRodata], OutAddr[OutRodata], OutSize[OutRodata], OutSize[OutRodata]);
  Segment(2, 6, FileOff[OutData], OutAddr[OutData], OutSize[OutData],
    OutAddr[OutBss] + OutSize[OutBss] - OutAddr[OutData]);

  SectionHeader(1, ShtProgbits, ShfAlloc or ShfExec, OutAddr[OutText], FileOff[OutText], OutSize[OutText], 0, 0, Page, 0);
  SectionHeader(2, ShtProgbits, ShfAlloc, OutAddr[OutRodata], FileOff[OutRodata], OutSize[OutRodata], 0, 0, Page, 0);
  SectionHeader(3, ShtProgbits, 0, 0, FileOff[OutConfig], OutSize[OutConfig], 0, 0, 1, 0);
  SectionHeader(4, ShtProgbits, ShfAlloc or ShfWrite, OutAddr[OutData], FileOff[OutData], OutSize[OutData], 0, 0, Page, 0);
  SectionHeader(5, ShtNobits, ShfAlloc or ShfWrite, OutAddr[OutBss], FileOff[OutBss], OutSize[OutBss], 0, 0, Page, 0);
  SectionHeader(6, ShtSymtab, 0, 0, SymOff, SymCount * 24, 7, 1, 8, 24);
  SectionHeader(7, ShtStrtab, 0, 0, StrOff, Length(Str), 0, 0, 1, 0);
  SectionHeader(8, ShtStrtab, 0, 0, ShStrOff, Length(ShStr), 0, 0, 1, 0);

  F := TFileStream.Create(Path, fmCreate);
  try
    F.WriteBuffer(Image[0], Length(Image));
  finally
    F.Free;
  end;
end;

procedure SortFixups(L, R: LongInt);
var
  I, J: LongInt;
  P, T: QWord;
begin
  I := L; J := R; P := Fixups[(L + R) div 2];
  repeat
    while Fixups[I] < P do Inc(I);
    while Fixups[J] > P do Dec(J);
    if I <= J then
    begin
      T := Fixups[I]; Fixups[I] := Fixups[J]; Fixups[J] := T;
      Inc(I); Dec(J);
    end;
  until I > J;
  if L < J then SortFixups(L, J);
  if I < R then SortFixups(I, R);
end;

function RelocTable: TBytes;
var
  I, J, K, Used: LongInt;
  PageRva: QWord;

  procedure Add(V: QWord; Bytes: LongInt);
  var
    N: LongInt;
  begin
    if Used + Bytes > Length(Result) then
      SetLength(Result, (Used + Bytes) * 2);
    for N := 0 to Bytes - 1 do
    begin
      Result[Used] := V and $FF;
      V := V shr 8;
      Inc(Used);
    end;
  end;

begin
  Result := nil;
  Used := 0;
  if FixupCount > 1 then
    SortFixups(0, FixupCount - 1);
  I := 0;
  while I < FixupCount do
  begin
    PageRva := (Fixups[I] shr 4) and not QWord(Page - 1);
    J := I;
    while (J < FixupCount) and (((Fixups[J] shr 4) and not QWord(Page - 1)) = PageRva) do
      Inc(J);
    Add(PageRva, 4);
    Add(8 + 2 * (J - I + (J - I) and 1), 4);
    for K := I to J - 1 do
      Add((QWord(Fixups[K] and $F) shl 12) or ((Fixups[K] shr 4) and (Page - 1)), 2);
    if Odd(J - I) then
      Add(0, 2);
    I := J;
  end;
  { порожня таблиця: один блок без поправок, щоб образ лишався переміщуваним }
  if Used = 0 then
  begin
    Add(Page, 4); Add(12, 4); Add(0, 4);
  end;
  SetLength(Result, Used);
end;

procedure WritePe(const Path: string);
var
  O, S, At: LongInt;
  Work, Relocs: TBytes;
  TextRaw, RdataRaw, DataRaw, RelocRaw, RelocRva, FileSize, Entry_: QWord;
  DataVirtual, TextRva, RdataRva, DataRva: QWord;
  F: TFileStream;

  procedure Header(N: LongInt; const Name: string; VirtualSize, Rva, RawSize, Raw: QWord; Flags: LongWord);
  var
    P: QWord;
    I: LongInt;
  begin
    P := 64 + 24 + 240 + QWord(N) * 40;
    for I := 1 to Length(Name) do
      Put(P + I - 1, Ord(Name[I]), 1);
    Put(P + 8, VirtualSize, 4);
    Put(P + 12, Rva, 4);
    Put(P + 16, RawSize, 4);
    Put(P + 20, Raw, 4);
    Put(P + 36, Flags, 4);
  end;

begin
  if OutSize[OutConfig] > 0 then
    Fail('.bootloader-config у застосунку UEFI');
  { спершу вміст у тимчасовому буфері: релокації дають перелік поправок }
  for At := 0 to 4 do
    FileOff[At] := OutAddr[At] - Base;
  FileOff[OutConfig] := 0;
  SetLength(Image, OutAddr[OutBss] - Base);
  FillChar(Image[0], Length(Image), 0);
  FillChar(Image[0], OutSize[OutText], $CC);
  for O := 0 to High(Objects) do
    for S := 0 to High(Objects[O].Sections) do
      with Objects[O].Sections[S] do
        if Live and (Output <> OutBss) and (Kind <> ShtNobits) and (Size > 0) then
          Move(Objects[O].Data[Offset], Image[FileOff[Output] + (Address - OutAddr[Output])], Size);
  for O := 0 to High(Objects) do
    for S := 0 to High(Objects[O].Sections) do
      if Objects[O].Sections[S].Live then
        Relocate(O, S);
  if not Globals.Find('_start', At) then
    Fail('немає _start');
  O := QWord(PtrUInt(Pointer(Globals.Objects[At]))) shr 32;
  S := QWord(PtrUInt(Pointer(Globals.Objects[At]))) and $FFFFFFFF;
  Entry_ := Objects[O].Sections[Objects[O].Symbols[S].Section].Address + Objects[O].Symbols[S].Value - ImageBase;
  Relocs := RelocTable;
  Work := Image;

  TextRva := OutAddr[OutText] - ImageBase;
  RdataRva := OutAddr[OutRodata] - ImageBase;
  DataRva := OutAddr[OutData] - ImageBase;
  DataVirtual := OutAddr[OutBss] + OutSize[OutBss] - OutAddr[OutData];
  RelocRva := AlignUp(DataRva + DataVirtual, Page);
  TextRaw := AlignUp(OutSize[OutText], FileAlign);
  RdataRaw := AlignUp(OutSize[OutRodata], FileAlign);
  DataRaw := AlignUp(OutSize[OutData], FileAlign);
  RelocRaw := AlignUp(Length(Relocs), FileAlign);
  FileSize := FileAlign + TextRaw + RdataRaw + DataRaw + RelocRaw;
  Image := nil;
  SetLength(Image, FileSize);
  FillChar(Image[0], FileSize, 0);
  if OutSize[OutText] > 0 then
    Move(Work[FileOff[OutText]], Image[FileAlign], OutSize[OutText]);
  if OutSize[OutRodata] > 0 then
    Move(Work[FileOff[OutRodata]], Image[FileAlign + TextRaw], OutSize[OutRodata]);
  if OutSize[OutData] > 0 then
    Move(Work[FileOff[OutData]], Image[FileAlign + TextRaw + RdataRaw], OutSize[OutData]);
  Move(Relocs[0], Image[FileAlign + TextRaw + RdataRaw + DataRaw], Length(Relocs));

  Put(0, $5A4D, 2);
  Put($3C, 64, 4);
  Put(64, $4550, 4);
  Put(68, $8664, 2);                     { x86-64 }
  Put(70, 4, 2);                         { секцій }
  Put(84, 240, 2);
  Put(86, $0022, 2);                     { EXECUTABLE, LARGE_ADDRESS_AWARE }
  Put(88, $20B, 2);                      { PE32+ }
  Put(92, TextRaw, 4);
  Put(96, RdataRaw + DataRaw + RelocRaw, 4);
  Put(104, Entry_, 4);
  Put(108, TextRva, 4);
  Put(112, ImageBase, 8);
  Put(120, Page, 4);
  Put(124, FileAlign, 4);
  Put(136, 2, 2);                        { версія підсистеми }
  Put(144, AlignUp(RelocRva + Length(Relocs), Page), 4);
  Put(148, FileAlign, 4);
  Put(156, 10, 2);                       { EFI application }
  Put(160, $10000, 8); Put(168, $1000, 8);
  Put(176, $10000, 8); Put(184, $1000, 8);
  Put(196, 16, 4);
  Put(200 + 5 * 8, RelocRva, 4);         { каталог поправок }
  Put(204 + 5 * 8, Length(Relocs), 4);
  Header(0, '.text', OutSize[OutText], TextRva, TextRaw, FileAlign, $60000020);
  Header(1, '.rdata', OutSize[OutRodata], RdataRva, RdataRaw, FileAlign + TextRaw, $40000040);
  Header(2, '.data', DataVirtual, DataRva, DataRaw, FileAlign + TextRaw + RdataRaw, $C0000040);
  Header(3, '.reloc', Length(Relocs), RelocRva, RelocRaw, FileAlign + TextRaw + RdataRaw + DataRaw, $42000040);

  F := TFileStream.Create(Path, fmCreate);
  try
    F.WriteBuffer(Image[0], Length(Image));
  finally
    F.Free;
  end;
end;

begin
  Efi := (ParamCount = 3) and (ParamStr(1) = '--efi');
  if not Efi and (ParamCount <> 2) then
    Fail('використання: wsm_link [--efi] ВИХІД link.res');
  if Efi then
    Base := ImageBase + Page;
  ReadList(ParamStr(ParamCount));
  CollectGlobals;
  CollectLive;
  Layout;
  if Efi then
    WritePe(ParamStr(2))
  else
    WriteElf(ParamStr(1));
end.
