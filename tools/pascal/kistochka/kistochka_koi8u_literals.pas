{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Аудит текстових літералів у джерелах системи: скільки з них несуть UTF-8.

  Вказівка власника #2506: усередині Вишні текст - байти KOI8-U, а UTF-8
  лишається тільки на межах із зовнішніми форматами. Коментарі й документи
  це не стосується, тому рахуємо не "рядки з кирилицею", а саме вміст
  рядкових літералів: їхні байти потрапляють в образ і в порівняння з FPC.

  Лексер Кісточки вже знає, де рядок, а де коментар чи апостроф у слові
  ("ім'я"), тому чужий сканер тут не потрібен - це і є звірка нашим же
  лексером.

  Друк: по одному рядку на файл із ненульовим числом, потім підсумок
  `KOI8U_LITERALS files=N literals=M sequences=K`. Код виходу 0 завжди:
  це вимір, а не гейт. Ратчет знято після міграції 2026-12-21.

  Без SysUtils і Classes (#2204): це власне джерело Кісточки, тож воно мусить
  лишатися в тій підмножині, яку Кісточка збирає сама. Файли читає open(2),
  read(0) і close(3), каталог - getdents64(217), аргументи - /proc/self/cmdline,
  так само, як драйвер kistochka.lpr. Ні TFileStream, ні TSearchRec, ні Format. }
program kistochka_koi8u_literals;

{$mode fpc}{$H-}{$J-}{$asmmode intel}{$CODEPAGE UTF8}

uses
  kistochka_lexer;

const
  { open(2): O_RDONLY і O_DIRECTORY (040000 вісімкове). }
  O_RDONLY = 0;
  O_DIRECTORY = 65536;
  { linux_dirent64: d_ino(8) d_off(8) d_reclen(2) d_type(1) d_name[].
    Тому зміщення в записі - сталі, і record не потрібен. }
  DirEntryReclenOffset = 16;
  DirEntryTypeOffset = 18;
  DirEntryNameOffset = 19;
  DtDir = 4;
  DirBufferBytes = 8192;
  MaxSourceBytes = 1048576;
  MaxPathBytes = 255;
  CommandLineBytes = 4096;
  MaxArguments = 32;

type
  TDirBuffer = array[0..DirBufferBytes - 1] of Byte;
  TSourceBuffer = array[0..MaxSourceBytes] of Char;

var
  PathBuffer: array[0..MaxPathBytes + 1] of Char;
  SourceBuffer: TSourceBuffer;
  SourceLength: LongInt;
  FilesScanned: LongInt;
  LiteralsWithUtf8: LongInt;
  Sequences: LongInt;
  Verbose: Boolean;
  CommandLine: array[0..CommandLineBytes - 1] of Char;
  ArgumentOffsets: array[0..MaxArguments - 1] of LongInt;
  ArgumentLengths: array[0..MaxArguments - 1] of LongInt;
  CommandArgCount: LongInt;
  CommandLinePath: PChar = '/proc/self/cmdline';

function OpenSyscall(Path: PChar; Flags, Mode: LongInt): LongInt;
  assembler; nostackframe;
asm
  mov rax, 2
  syscall
  ret
end;

function ReadSyscall(Fd: LongInt; Buffer: Pointer; Count: LongInt): LongInt;
  assembler; nostackframe;
asm
  mov rax, 0
  syscall
  ret
end;

function CloseSyscall(Fd: LongInt): LongInt;
  assembler; nostackframe;
asm
  mov rax, 3
  syscall
  ret
end;

{ getdents64(2): номер 217. Той самий виклик, що його робить libc, тільки
  без struct dirent і без TSearchRec. }
function GetDentsSyscall(Fd: LongInt; Buffer: Pointer; Count: LongInt): LongInt;
  assembler; nostackframe;
asm
  mov rax, 217
  syscall
  ret
end;

{ ShortString не гарантує нуля в кінці, а open(2) читає шлях до нуля. }
function PathZ(const Path: ShortString): PChar;
var
  K, N: LongInt;
begin
  N := Length(Path);
  if N > MaxPathBytes then
    N := MaxPathBytes;
  for K := 1 to N do
    PathBuffer[K - 1] := Path[K];
  PathBuffer[N] := #0;
  PathZ := @PathBuffer[0];
end;

procedure AppendChar(var Target: ShortString; Value: Char);
var
  TargetLength: LongInt;
begin
  TargetLength := Length(Target);
  if TargetLength >= 255 then
    Halt(2);
  Target[TargetLength + 1] := Value;
  Target[0] := Chr(TargetLength + 1);
end;

procedure AppendText(var Target: ShortString; const Addition: ShortString);
var
  I, TargetLength, AdditionLength: LongInt;
begin
  TargetLength := Length(Target);
  AdditionLength := Length(Addition);
  if AdditionLength > 255 - TargetLength then
    Halt(2);
  for I := 1 to AdditionLength do
    Target[TargetLength + I] := Addition[I];
  Target[0] := Chr(TargetLength + AdditionLength);
end;

{ Вирівнювання до сталої ширини: стара версія кликала Format('%-52s'). }
procedure WritePadded(const Text: ShortString; Width: LongInt);
var
  K: LongInt;
begin
  Write(Text);
  for K := Length(Text) + 1 to Width do
    Write(' ');
end;

function SameShortString(const First, Second: ShortString): Boolean;
var
  I: LongInt;
begin
  SameShortString := False;
  if Length(First) <> Length(Second) then
    Exit;
  for I := 1 to Length(First) do
    if First[I] <> Second[I] then
      Exit;
  SameShortString := True;
end;

{ Чи кінчається ім'я на '.pas' без урахування регістру - це заміна
  LowerCase(ExtractFileExt(Name)) без SysUtils. }
function HasPascalExtension(const Name: ShortString): Boolean;
var
  N: LongInt;

  function Lower(C: Char): Char;
  begin
    if (C >= 'A') and (C <= 'Z') then
      Lower := Chr(Ord(C) + 32)
    else
      Lower := C;
  end;

begin
  N := Length(Name);
  HasPascalExtension := (N > 4) and
    (Name[N - 3] = '.') and
    (Lower(Name[N - 2]) = 'p') and
    (Lower(Name[N - 1]) = 'a') and
    (Lower(Name[N]) = 's');
end;

{ Аргументи беремо з /proc/self/cmdline: ParamStr/ParamCount живуть у System,
  якого в образі Кісточки немає. }
procedure ReadCommandLine;
var
  Fd, Total, Got, I: LongInt;
begin
  Fd := OpenSyscall(CommandLinePath, O_RDONLY, 0);
  if Fd < 0 then
    Halt(2);
  Total := 0;
  repeat
    Got := ReadSyscall(Fd, @CommandLine[Total], CommandLineBytes - Total);
    if Got < 0 then
    begin
      CloseSyscall(Fd);
      Halt(2);
    end;
    if Got = 0 then
      Break;
    Inc(Total, Got);
    if Total >= CommandLineBytes then
    begin
      CloseSyscall(Fd);
      Halt(2);
    end;
  until False;
  CloseSyscall(Fd);
  CommandArgCount := 0;
  I := 0;
  while I < Total do
  begin
    if CommandArgCount >= MaxArguments then
      Halt(2);
    ArgumentOffsets[CommandArgCount] := I;
    while (I < Total) and (CommandLine[I] <> #0) do
      Inc(I);
    ArgumentLengths[CommandArgCount] := I - ArgumentOffsets[CommandArgCount];
    Inc(CommandArgCount);
    Inc(I);
  end;
end;

function ArgumentText(Index: LongInt): ShortString;
var
  I: LongInt;
begin
  ArgumentText := '';
  if (Index < 0) or (Index >= CommandArgCount) then
    Exit;
  for I := 0 to ArgumentLengths[Index] - 1 do
    AppendChar(ArgumentText, CommandLine[ArgumentOffsets[Index] + I]);
end;

function IsUtf8Lead(B: Byte): Boolean;
begin
  IsUtf8Lead := (B >= $C2) and (B <= $F4);
end;

function IsUtf8Tail(B: Byte): Boolean;
begin
  IsUtf8Tail := (B >= $80) and (B <= $BF);
end;

{ Лічить UTF-8 послідовності всередині одного рядкового літерала.
  Зміщення й довжина - у байтах джерела, тож беремо їх із буфера читача. }
function CountSequences(Start, Count: LongInt): LongInt;
var
  Bytes: PByte;
  I, Found: LongInt;
begin
  Bytes := PByte(@SourceBuffer[0]);
  Found := 0;
  I := Start;
  while (I < Start + Count - 1) and (I < SourceLength) do
  begin
    if IsUtf8Lead(Bytes[I]) and IsUtf8Tail(Bytes[I + 1]) then
    begin
      Inc(Found);
      Inc(I, 2);
    end
    else
      Inc(I);
  end;
  CountSequences := Found;
end;

procedure AuditFile(const Path: ShortString);
var
  L: TLexer;
  Token: TToken;
  Fd, Total, Got, InFile, SequencesHere, Found: LongInt;
begin
  Fd := OpenSyscall(PathZ(Path), O_RDONLY, 0);
  if Fd < 0 then
  begin
    { SKIP: файл не знайдено. Кирилиця - байтами #$HH: ShortString-літерал
      FPC перекодовує в системну сторінку, і під LC_ALL=C текст стає '?'.
      Так само робить драйвер kistochka.lpr. }
    WriteLn('SKIP: '#$D1#$84#$D0#$B0#$D0#$B9#$D0#$BB' '#$D0#$BD#$D0#$B5' '#$D0#$B7#$D0#$BD#$D0#$B0#$D0#$B9#$D0#$B4#$D0#$B5#$D0#$BD#$D0#$BE' ', Path);
    Exit;
  end;
  Total := 0;
  repeat
    Got := ReadSyscall(Fd, @SourceBuffer[Total], MaxSourceBytes - Total);
    if Got <= 0 then
      Break;
    Inc(Total, Got);
  until Total >= MaxSourceBytes;
  CloseSyscall(Fd);

  Inc(FilesScanned);
  if Total = 0 then
    Exit;

  SourceLength := Total;
  LexerInit(L, @SourceBuffer[0], Total);
  InFile := 0;
  SequencesHere := 0;
  repeat
    Token := LexerNext(L);
    if (Token.Kind = tkString) and (Token.Length > 0) then
    begin
      Found := CountSequences(Token.Offset, Token.Length);
      SequencesHere := SequencesHere + Found;
      if Found > 0 then
        Inc(InFile);
    end;
  until (Token.Kind = tkEof) or (Token.Kind = tkInvalid) or (L.Error <> leNone);

  if InFile > 0 then
  begin
    Inc(LiteralsWithUtf8, InFile);
    Inc(Sequences, SequencesHere);
    if Verbose then
    begin
      Write('  ');
      WritePadded(Path, 52);
      Write(' '#$D0#$BB#$D1#$96#$D1#$82#$D0#$B5#$D1#$80#$D0#$B0#$D0#$BB#$D1#$96#$D0#$B2' ', InFile, ', '#$D0#$BF#$D0#$BE#$D1#$81#$D0#$BB#$D1#$96#$D0#$B4#$D0#$BE#$D0#$B2#$D0#$BD#$D0#$BE#$D1#$81#$D1#$82#$D0#$B5#$D0#$B9' ', SequencesHere);
      WriteLn;
    end;
  end;
end;

function DirectoryExists(const Path: ShortString): Boolean;
var
  Fd: LongInt;
begin
  Fd := OpenSyscall(PathZ(Path), O_RDONLY or O_DIRECTORY, 0);
  DirectoryExists := Fd >= 0;
  if Fd >= 0 then
    CloseSyscall(Fd);
end;

procedure WalkDir(const Dir: ShortString);
var
  Buffer: TDirBuffer;
  Base: PByte;
  Fd, Got, Position, NameLength, Reclen, I: LongInt;
  EntryType: Byte;
  Name, Path: ShortString;
begin
  Fd := OpenSyscall(PathZ(Dir), O_RDONLY or O_DIRECTORY, 0);
  if Fd < 0 then
    Exit;
  Base := @Buffer[0];
  repeat
    Got := GetDentsSyscall(Fd, @Buffer[0], DirBufferBytes);
    if Got <= 0 then
      Break;
    Position := 0;
    while Position < Got do
    begin
      Reclen := LongInt(Base[Position + DirEntryReclenOffset]) +
        LongInt(Base[Position + DirEntryReclenOffset + 1]) * 256;
      if Reclen <= DirEntryNameOffset then
        Break;
      EntryType := Base[Position + DirEntryTypeOffset];
      NameLength := Reclen - DirEntryNameOffset;
      Name := '';
      I := 0;
      while (I < NameLength) and (Base[Position + DirEntryNameOffset + I] <> 0) do
      begin
        AppendChar(Name, Chr(Base[Position + DirEntryNameOffset + I]));
        Inc(I);
      end;
      if not ((Name = '.') or (Name = '..')) then
      begin
        Path := Dir;
        if (Length(Path) > 0) and (Path[Length(Path)] <> '/') then
          AppendChar(Path, '/');
        AppendText(Path, Name);
        if EntryType = DtDir then
          WalkDir(Path)
        else if HasPascalExtension(Name) then
          AuditFile(Path);
      end;
      Inc(Position, Reclen);
    end;
  until False;
  CloseSyscall(Fd);
end;

var
  I: LongInt;
  Argument: ShortString;
  Found: Boolean;
begin
  Verbose := True;
  Found := False;
  ReadCommandLine;
  for I := 1 to CommandArgCount - 1 do
  begin
    Argument := ArgumentText(I);
    if SameShortString(Argument, '--quiet') then
      Verbose := False
    else if SameShortString(Argument, '--help') then
    begin
      WriteLn(#$D0#$92#$D0#$B8#$D0#$BA#$D0#$BE#$D1#$80#$D0#$B8#$D1#$81#$D1#$82#$D0#$B0#$D0#$BD#$D0#$BD#$D1#$8F': kistochka-koi8u-literals [--quiet] '#$D0#$9A#$D0#$90#$D0#$A2#$D0#$90#$D0#$9B#$D0#$9E#$D0#$93' ['#$D0#$9A#$D0#$90#$D0#$A2#$D0#$90#$D0#$9B#$D0#$9E#$D0#$93' ...]');
      Halt(2);
    end
    else if DirectoryExists(Argument) then
    begin
      Found := True;
      WalkDir(Argument);
    end
    else
    begin
      WriteLn(#$D0#$9F#$D0#$9E#$D0#$9C#$D0#$98#$D0#$9B#$D0#$9A#$D0#$90': '#$D0#$BD#$D0#$B5#$D0#$BC#$D0#$B0#$D1#$94' '#$D0#$BA#$D0#$B0#$D1#$82#$D0#$B0#$D0#$BB#$D0#$BE#$D0#$B3#$D1#$83' ', Argument);
      Halt(2);
    end;
  end;
  if not Found then
  begin
    WriteLn(#$D0#$92#$D0#$B8#$D0#$BA#$D0#$BE#$D1#$80#$D0#$B8#$D1#$81#$D1#$82#$D0#$B0#$D0#$BD#$D0#$BD#$D1#$8F': kistochka-koi8u-literals [--quiet] '#$D0#$9A#$D0#$90#$D0#$A2#$D0#$90#$D0#$9B#$D0#$9E#$D0#$93' ['#$D0#$9A#$D0#$90#$D0#$A2#$D0#$90#$D0#$9B#$D0#$9E#$D0#$93' ...]');
    Halt(2);
  end;
  WriteLn('KOI8U_LITERALS files=', FilesScanned, ' literals=', LiteralsWithUtf8,
    ' sequences=', Sequences);
end.
