{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Звіт покриття джерел ядра Кісточкою.

  Рахує окремо синтаксичний розбір і генерацію ELF64 для кожного unit.
  Unit перевіряється разом із мінімальною програмою-споживачем: так
  GenerateElfModules проходить справжній шлях backend, а не відмовляє
  лише тому, що окремий unit не є програмою.

  Використання: kistochka-kernel-report КАТАЛОГ }
program kistochka_kernel_report;

{$mode objfpc}{$H+}{$J-}

uses
  SysUtils, Classes, kistochka_ast, kistochka_parser, kistochka_codegen;

const
  { Нижня межа на main: 24/25 unit розбираються, 2/25 проходять backend.
    Зменшення будь-якого числа блокує повний kistochka-selftest. }
  MinimumParsed = 24;
  MinimumCodegen = 2;
  ProbeProgramText = 'program KistochkaKernelCoverage; begin end.';

type
  TParseErrorCounts = array[0..7] of LongInt;
  TCodeErrorCounts = array[TCodeError] of LongInt;

var
  ParseOk, ParseBad, CodegenOk, CodegenBad: LongInt;
  ParseByCode: TParseErrorCounts;
  CodegenByCode: TCodeErrorCounts;
  Files: TStringList;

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

function ProbeCodegen(Source: PChar; SourceLength: LongInt;
  var Arena: TAstArena; Root: TAstNodeId;
  out Error: TCodeError; out ErrorOffset, ErrorModule: LongInt): Boolean;
var
  Modules: TModuleList;
  ProgramArena: TAstArena;
  ProgramRoot: TAstNodeId;
  ProgramError: TParseError;
  ProgramSource: AnsiString;
  Image: TImage;
  ImageLength: LongInt;
begin
  Result := False;
  Error := ceNone;
  ErrorOffset := 0;
  ErrorModule := -1;
  ProgramSource := ProbeProgramText;
  if not ParseSourceWithAst(PChar(ProgramSource), Length(ProgramSource),
    ProgramArena, ProgramRoot, ProgramError) then
    Exit;
  Modules[0].Source := Source;
  Modules[0].SourceLength := SourceLength;
  Modules[0].Arena := @Arena;
  Modules[0].Root := Root;
  Modules[1].Source := PChar(ProgramSource);
  Modules[1].SourceLength := Length(ProgramSource);
  Modules[1].Arena := @ProgramArena;
  Modules[1].Root := ProgramRoot;
  Result := GenerateElfModules(Modules, 2, Image, ImageLength, Error,
    ErrorOffset, ErrorModule);
end;

procedure OneFile(const Path: string);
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
    if ProbeCodegen(PChar(SourceText), Length(SourceText), Arena, Root,
      CodeError, ErrorOffset, ErrorModule) then
    begin
      Inc(CodegenOk);
      WriteLn(Format('  codegen PASS    %-24s', [Name]));
    end
    else
    begin
      Inc(CodegenBad);
      Inc(CodegenByCode[CodeError]);
      WriteLn(Format('  codegen NOT_YET %-24s %s, байт %d, модуль %d',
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
  if ParamCount <> 1 then
  begin
    WriteLn('Використання: kistochka-kernel-report КАТАЛОГ');
    Halt(2);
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
    if FindFirst(IncludeTrailingPathDelimiter(Directory) + '*.pas',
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
      OneFile(Files[I]);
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
  WriteLn(Format('KISTOCHKA_KERNEL_COVERAGE parse=%d/%d codegen=%d/%d',
    [ParseOk, ParseOk + ParseBad, CodegenOk, ParseOk + ParseBad]));

  if (ParseOk < MinimumParsed) or (CodegenOk < MinimumCodegen) then
  begin
    WriteLn(StdErr, 'Kistochka kernel coverage fell below the accepted floor');
    Halt(1);
  end;
end.
