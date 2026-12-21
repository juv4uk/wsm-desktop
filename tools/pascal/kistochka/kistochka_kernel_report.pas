{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Звіт покриття джерел ядра Кісточкою.

  Рахує окремо синтаксичний розбір і генерацію ELF64 для кожного unit.
  Unit перевіряється разом із мінімальною програмою-споживачем: так
  GenerateElfModules проходить справжній шлях backend, а не відмовляє
  лише тому, що окремий unit не є програмою.

  Використання: kistochka-kernel-report КАТАЛОГ }
program kistochka_kernel_report;

{$mode objfpc}{$H+}{$J-}{$CODEPAGE UTF8}

uses
  SysUtils, Classes, kistochka_ast, kistochka_parser, kistochka_codegen,
  cwstring;   { хост-програма звіту: кириличні підписи потребують менеджера рядків }

const
  { Нижня межа на main: 24/25 unit розбираються, 2/25 проходять backend.
    Зменшення будь-якого числа блокує повний kistochka-selftest. }
  MinimumParsed = 24;
  MinimumCodegen = 2;
  ProbeProgramText = 'program KistochkaKernelCoverage; begin end.';
  { Скільки додаткових каталогів пошуку unit-ів приймаємо. }
  MaxExtraDirs = 8;
  { Що сканувати: юніти й програми/драйвери. }
  ScanMasks: array[0..1] of string = ('*.pas', '*.lpr');

type
  TParseErrorCounts = array[0..7] of LongInt;
  TCodeErrorCounts = array[TCodeError] of LongInt;

var
  { Каталоги, де шукати unit-и поза каталогом під тестом. }
  ExtraDirs: array[0..MaxExtraDirs - 1] of string;
  ExtraCount: LongInt;
  ParseOk, ParseBad, CodegenOk, CodegenBad: LongInt;
  ParseByCode: TParseErrorCounts;
  CodegenByCode: TCodeErrorCounts;
  { Скільки залежностей не розібралося і скільки модулів через це
    отримали ceUnknownName. Без цього числа звіт показував відмову
    кодогенерації там, де насправді бракувало розібраного unit-а. }
  DepParseFailed: LongInt;
  DepMissing: LongInt;
  DepBlockedModules: LongInt;
  DepFailedName: string;
  DepFailedLine: LongInt;
  Files: TStringList;
  MaskIndex: LongInt;
  { Межі на цей прогін. Корпус ядра і власні модулі Кісточки мають різні
    межі, тож виклик задає їх змінними середовища, а не перезбиранням. }
  MinParse, MinCodegen: LongInt;

{ Межа зі змінної середовища: порожньо - лишити усталену, '-' - вимкнути
  перевірку (серія самозбору міряє рух, а не абсолютну межу). }
function FloorFromEnv(const Name: string; Default: LongInt): LongInt;
var
  Raw: string;
  Value, Code: LongInt;
begin
  Result := Default;
  Raw := Trim(GetEnvironmentVariable(Name));
  if Raw = '' then Exit;
  if Raw = '-' then Exit(-1);
  Val(Raw, Value, Code);
  if (Code = 0) and (Value >= 0) then
    Result := Value;
end;

function CodeErrorName(Code: TCodeError): ShortString;
begin
  case Code of
    ceNotProgram: Result := 'ceNotProgram';
    ceUnsupported: Result := 'ceUnsupported';
    ceUnknownName: Result := 'ceUnknownName';
    ceDuplicateName: Result := 'ceDuplicateName';
    ceTypeMismatch: Result := 'ceTypeMismatch';
    ceNumberRange: Result := 'ceNumberRange';
    ceTooLarge: Result := 'ceTooLarge';
  else
    Result := 'ceNone';
  end;
end;

type
  TDepArenas = array[0..KISTOCHKA_MAX_MODULES - 1] of TAstArena;

var
  { Поза стеком: кожна арена - 1,5 МБ. }
  DepArenas: TDepArenas;
  DepRoots: array[0..KISTOCHKA_MAX_MODULES - 1] of TAstNodeId;
  DepSources: array[0..KISTOCHKA_MAX_MODULES - 1] of AnsiString;

{ Імена з `uses`. Текст беремо грубо, бо розділ uses стоїть на початку. }
function UsesNames(const Text: AnsiString): TStringList;
var
  I, J: LongInt;
  S, Line, Name, Part: AnsiString;
  InUses: Boolean;
begin
  Result := TStringList.Create;
  S := Text;
  InUses := False;
  I := 1;
  while I <= Length(S) do
  begin
    J := I;
    while (J <= Length(S)) and (S[J] <> #10) do Inc(J);
    Line := Copy(S, I, J - I);
    I := J + 1;
    if Pos('uses', LowerCase(string(Line))) > 0 then InUses := True;
    if InUses then
    begin
      if Pos(';', Line) > 0 then InUses := False;
      Name := StringReplace(string(Line), 'uses', '', [rfReplaceAll]);
      Name := StringReplace(Name, ';', '', [rfReplaceAll]);
      Name := StringReplace(Name, '{', '', [rfReplaceAll]);
      Name := StringReplace(Name, '}', '', [rfReplaceAll]);
      { У рядку uses може бути кілька імен через кому: брати лише
        перше означало б не довантажити решту залежностей, і батько
        падав би з ceUnknownName на власному ж uses. }
      while Name <> '' do
      begin
        J := Pos(',', Name);
        if J > 0 then
        begin
          Part := Trim(Copy(Name, 1, J - 1));
          Name := Copy(Name, J + 1, Length(Name) - J);
        end
        else
        begin
          Part := Trim(Name);
          Name := '';
        end;
        if (Part <> '') and (Part[1] in ['a'..'z', 'A'..'Z']) then
          Result.Add(LowerCase(Part));
      end;
    end;
  end;
end;

{ Додаткові каталоги пошуку unit-ів: передаються після основного.
  Без них unit поза каталогом під тестом (kernel/wsm_block.pas,
  ui/src/vy_frame.pas) не знаходився, і `uses wsm_block` ставало
  ceUnknownName - це не відмова кодогенерації, а незнайдений файл. }
function DepFileFor(const Dir, Name: string): string;
var
  I: LongInt;
  Candidate: string;
begin
  Result := '';
  Candidate := IncludeTrailingPathDelimiter(Dir) + Name + '.pas';
  if FileExists(Candidate) then
    Exit(Candidate);
  for I := 0 to ExtraCount - 1 do
  begin
    Candidate := IncludeTrailingPathDelimiter(ExtraDirs[I]) + Name + '.pas';
    if FileExists(Candidate) then
      Exit(Candidate);
  end;
end;

function ProbeCodegen(const Dir: string; Source: PChar; SourceLength: LongInt;
  var Arena: TAstArena; Root: TAstNodeId; IsProgram: Boolean;
  out Error: TCodeError; out ErrorOffset, ErrorModule: LongInt): Boolean;
var
  Modules: TModuleList;
  ProgramArena: TAstArena;
  ProgramRoot: TAstNodeId;
  ProgramError: TParseError;
  ProgramSource: AnsiString;
  Image: TImage;
  ImageLength: LongInt;
  Names: TStringList;
  DepText: TStringList;
  DepPath: string;
  I, Count, Main: LongInt;
begin
  Result := False;
  Error := ceNone;
  ErrorOffset := 0;
  ErrorModule := -1;
  { Для unit-а потрібна синтетична програма-споживач: сам unit програмою
    не є. Для .lpr навпаки - він уже програма, і обгортка зіпсувала б
    справжній заголовок. }
  ProgramSource := ProbeProgramText;
  if not IsProgram then
    if not ParseSourceWithAst(PChar(ProgramSource), Length(ProgramSource),
      ProgramArena, ProgramRoot, ProgramError) then
      Exit;

  { Залежності йдуть ПЕРЕД файлом під тестом: шлюз uses дивиться лише
    на Modules[0..Index-1], тож при Index = 0 він не бачив нічого і
    будь-яке ім'я в uses ставало "невідомим". Через це звіт показував
    ceUnknownName там, де його немає. }
  Count := 0;
  Names := UsesNames(AnsiString(Source));
  try
    for I := 0 to Names.Count - 1 do
    begin
      if Count >= KISTOCHKA_MAX_MODULES - 2 then Break;
      DepPath := DepFileFor(Dir, Names[I]);
      if DepPath = '' then
      begin
        Inc(DepMissing);
        Continue;
      end;
      DepText := TStringList.Create;
      try
        DepText.LoadFromFile(DepPath);
        DepSources[Count] := AnsiString(DepText.Text);
      finally
        DepText.Free;
      end;
      if not ParseSourceWithAst(PChar(DepSources[Count]),
        Length(DepSources[Count]), DepArenas[Count], DepRoots[Count],
        ProgramError) then
      begin
        Inc(DepParseFailed);
        if DepFailedName = '' then
        begin
          DepFailedName := ExtractFileName(DepPath);
          DepFailedLine := ProgramError.Line;
        end;
        Continue;
      end;
      Modules[Count].Source := PChar(DepSources[Count]);
      Modules[Count].SourceLength := Length(DepSources[Count]);
      Modules[Count].Arena := @DepArenas[Count];
      Modules[Count].Root := DepRoots[Count];
      Inc(Count);
    end;
  finally
    Names.Free;
  end;

  Main := Count;
  Modules[Main].Source := Source;
  Modules[Main].SourceLength := SourceLength;
  Modules[Main].Arena := @Arena;
  Modules[Main].Root := Root;
  Inc(Count);

  if not IsProgram then
  begin
    Modules[Count].Source := PChar(ProgramSource);
    Modules[Count].SourceLength := Length(ProgramSource);
    Modules[Count].Arena := @ProgramArena;
    Modules[Count].Root := ProgramRoot;
    Inc(Count);
  end;

  Result := GenerateElfModules(Modules, Count, Image, ImageLength, Error,
    ErrorOffset, ErrorModule);
end;

procedure OneFile(const Dir, Path: string);
var
  F: TStringList;
  SourceText: AnsiString;
  Arena: TAstArena;
  Root: TAstNodeId;
  ParseError: TParseError;
  CodeError: TCodeError;
  ErrorOffset, ErrorModule: LongInt;
  Name: string;
begin
  Name := ExtractFileName(Path);
  F := TStringList.Create;
  try
    F.LoadFromFile(Path);
    SourceText := F.Text;
    if not ParseSourceWithAst(PChar(SourceText), Length(SourceText), Arena,
      Root, ParseError) then
    begin
      Inc(ParseBad);
      if Ord(ParseError.Code) <= High(ParseByCode) then
        Inc(ParseByCode[Ord(ParseError.Code)]);
      WriteLn(Format('  parse NOT_YET %-24s код %d, рядок %d',
        [Name, Ord(ParseError.Code), ParseError.Line]));
      Exit;
    end;
    Inc(ParseOk);
    DepFailedName := '';
    DepFailedLine := 0;
    if ProbeCodegen(Dir, PChar(SourceText), Length(SourceText), Arena, Root,
      (Arena.Nodes[Root].Kind = akProgram),
      CodeError, ErrorOffset, ErrorModule) then
    begin
      Inc(CodegenOk);
      WriteLn(Format('  codegen PASS    %-24s', [Name]));
    end
    else
    begin
      Inc(CodegenBad);
      Inc(CodegenByCode[CodeError]);
      if (CodeError = ceUnknownName) and (DepFailedName <> '') then
      begin
        Inc(DepBlockedModules);
        WriteLn(Format('  codegen DEP_BLOCKED %-20s залежність %s не розібрано, рядок %d',
          [Name, DepFailedName, DepFailedLine]));
      end
      else if ErrorModule = 0 then
        WriteLn(Format('  codegen NOT_YET %-24s %s, байт %d, модуль %d',
          [Name, CodeErrorName(CodeError), ErrorOffset, ErrorModule]))
      else
        { Зсув належить модулю-залежності, а не файлу під тестом. Друкувати
          його як "байт" без позначки означало б посилати читача шукати
          місце в чужому файлі: саме так байт 8435 лягав за кінець
          wsm.kheap.pas. }
        WriteLn(Format('  codegen NOT_YET %-24s %s, байт %d у залежності %d',
          [Name, CodeErrorName(CodeError), ErrorOffset, ErrorModule]));
    end;
  finally
    F.Free;
  end;
end;

var
  SR: TSearchRec;
  I: LongInt;
  Directory: string;
begin
  if ParamCount < 1 then
  begin
    WriteLn('Використання: kistochka-kernel-report КАТАЛОГ [ЩЕ_КАТАЛОГ ...]');
    Halt(2);
  end;

  { Додаткові каталоги - тим, хто викликає: звіт не має вгадувати
    структуру дерева. }
  ExtraCount := 0;
  I := 2;
  while I <= ParamCount do
  begin
    if ExtraCount >= MaxExtraDirs then
    begin
      WriteLn('Забагато каталогів пошуку (межа ', MaxExtraDirs, ')');
      Halt(2);
    end;
    ExtraDirs[ExtraCount] := ExcludeTrailingPathDelimiter(ParamStr(I));
    Inc(ExtraCount);
    Inc(I);
  end;

  Directory := ExcludeTrailingPathDelimiter(ParamStr(1));
  ParseOk := 0;
  ParseBad := 0;
  CodegenOk := 0;
  CodegenBad := 0;
  for I := Low(ParseByCode) to High(ParseByCode) do
    ParseByCode[I] := 0;
  for I := Ord(Low(TCodeError)) to Ord(High(TCodeError)) do
    CodegenByCode[TCodeError(I)] := 0;

  Files := TStringList.Create;
  try
    { Не лише *.pas: драйвер Кісточки - kistochka.lpr, і саме він
      справжня ціль самозбірки. Без .lpr звіт показував зелене замикання
      юнітів, хоч драйвер не збирався. }
    for MaskIndex := Low(ScanMasks) to High(ScanMasks) do
      if FindFirst(IncludeTrailingPathDelimiter(Directory) + ScanMasks[MaskIndex],
        faAnyFile, SR) = 0 then
      try
        repeat
          if (SR.Attr and faDirectory) = 0 then
            Files.Add(IncludeTrailingPathDelimiter(Directory) + SR.Name);
        until FindNext(SR) <> 0;
      finally
        FindClose(SR);
      end;
    Files.Sort;
    WriteLn('== Покриття Кісточки: ', Directory, ' ==');
    for I := 0 to Files.Count - 1 do
      OneFile(Directory, Files[I]);
  finally
    Files.Free;
  end;

  WriteLn;
  WriteLn(Format('parse:   %d/%d (відмов: %d)',
    [ParseOk, ParseOk + ParseBad, ParseBad]));
  WriteLn(Format('codegen: %d/%d (не згенеровано: %d)',
    [CodegenOk, ParseOk + ParseBad, CodegenBad + ParseBad]));
  WriteLn(Format('  parse peLexical=%d peForbidden=%d peUnexpected=%d',
    [ParseByCode[1], ParseByCode[2], ParseByCode[3]]));
  WriteLn(Format('  codegen ceUnsupported=%d ceUnknownName=%d ceTypeMismatch=%d',
    [CodegenByCode[ceUnsupported], CodegenByCode[ceUnknownName],
     CodegenByCode[ceTypeMismatch]]));
  if (DepParseFailed > 0) or (DepMissing > 0) or (DepBlockedModules > 0) then
    WriteLn(Format('  deps: не розібрано %d, не знайдено %d; через це ceUnknownName у %d модулів',
      [DepParseFailed, DepMissing, DepBlockedModules]));
  WriteLn(Format('KISTOCHKA_KERNEL_COVERAGE parse=%d/%d codegen=%d/%d',
    [ParseOk, ParseOk + ParseBad, CodegenOk, ParseOk + ParseBad]));

  MinParse := FloorFromEnv('KISTOCHKA_COVERAGE_MIN_PARSE', MinimumParsed);
  MinCodegen := FloorFromEnv('KISTOCHKA_COVERAGE_MIN_CODEGEN', MinimumCodegen);
  if ((MinParse >= 0) and (ParseOk < MinParse)) or
     ((MinCodegen >= 0) and (CodegenOk < MinCodegen)) then
  begin
    WriteLn(StdErr, 'Kistochka kernel coverage fell below the accepted floor');
    Halt(1);
  end;
end.
