{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Перевіряє дерево залежностей UI-модулів для ядрової збірки. }
program wsm_kernel_path_check;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, Classes, cwstring;

const
  DefaultSourceDir = 'ui/src';
  DefaultRootUnit = 'vy_scene';

  ForbiddenUnits: array[0..7] of string = (
    'SysUtils', 'Classes', 'BaseUnix', 'Sockets',
    'ctypes', 'DateUtils', 'fpjson', 'jsonparser'
  );
  UnverifiedUnits: array[0..0] of string = ('Math');
  { Хостові одиниці: тягнуть fpjson, Classes, BaseUnix або Sockets,
    тобто те, чого в ядрі на -Tembedded немає. vy_mcp_host - локальний
    MCP-сервер: JSON-RPC, AF_UNIX і читання профілю доступу. Якщо він
    колись опиниться в дереві vy_scene, перевірка скаже HOST-ONLY, а не
    пропустить його мовчки. }
  HostOnlyUnits: array[0..3] of string = (
    'vy_net', 'vy_shepherd', 'vy_desk_packages', 'vy_mcp_host'
  );
  KernelExcludedUnits: array[0..0] of string = ('vy_os_host');

  SysUtilsNames: array[0..33] of string = (
    'IntToStr', 'StrToInt', 'StrToIntDef', 'Trim', 'TrimLeft',
    'TrimRight', 'Format', 'FormatFloat', 'FloatToStr', 'LowerCase',
    'UpperCase', 'CompareText', 'SameText', 'FileExists',
    'DirectoryExists', 'DeleteFile', 'RenameFile', 'ForceDirectories',
    'ExtractFileName', 'ExtractFileDir', 'IncludeTrailingPathDelimiter',
    'GetEnvironmentVariable', 'FileCreate', 'FileWrite', 'FileClose',
    'Now', 'Sleep', 'IntToHex', 'PathDelim', 'Exception',
    'TStringList', 'TFileStream', 'TBytes', 'TDateTime'
  );

  IfNDefMarker = '{$IFNDEF WSM_KERNEL}';
  IfDefMarker = '{$IFDEF WSM_KERNEL}';
  { Ядро збирається з -Tembedded, тобто НЕ UNIX. Тому все під
    ⟨$IFDEF UNIX⟩ у збірку ядра не входить, і звати BaseUnix у
    vy_shepherd перешкодою - неправда. Обробляємо так само, як
    IFDEF WSM_KERNEL. }
  IfDefUnixMarker = '{$IFDEF UNIX}';
  EndIfMarker = '{$ENDIF}';

function IsIdentifierChar(C: Char): Boolean;
begin
  IsIdentifierChar := ((C >= 'A') and (C <= 'Z')) or
    ((C >= 'a') and (C <= 'z')) or
    ((C >= '0') and (C <= '9')) or (C = '_');
end;

function ContainsIdentifier(const Source, Identifier: string): Boolean;
var
  P, StartAt: SizeInt;
begin
  ContainsIdentifier := False;
  if (Source = '') or (Identifier = '') then
    Exit;
  StartAt := 1;
  while StartAt <= Length(Source) do
  begin
    P := Pos(Identifier, Copy(Source, StartAt, MaxInt));
    if P = 0 then
      Exit;
    Inc(P, StartAt - 1);
    if (P = 1) or (not IsIdentifierChar(Source[P - 1])) then
    begin
      if P + Length(Identifier) > Length(Source) then
      begin
        ContainsIdentifier := True;
        Exit;
      end;
      if not IsIdentifierChar(Source[P + Length(Identifier)]) then
      begin
        ContainsIdentifier := True;
        Exit;
      end;
    end;
    StartAt := P + Length(Identifier);
  end;
end;

function IsInArray(const Value: string; const Values: array of string): Boolean;
var
  I: LongInt;
begin
  for I := Low(Values) to High(Values) do
    if CompareText(Value, Values[I]) = 0 then
    begin
      IsInArray := True;
      Exit;
    end;
  IsInArray := False;
end;

function ListContains(const Values: TStrings; const Value: string): Boolean;
var
  I: LongInt;
begin
  for I := 0 to Values.Count - 1 do
    if CompareText(Values[I], Value) = 0 then
    begin
      ListContains := True;
      Exit;
    end;
  ListContains := False;
end;

procedure AddUnique(const Values: TStrings; const Value: string);
begin
  if (Value <> '') and not ListContains(Values, Value) then
    Values.Add(Value);
end;

function StripIfNDefMarker(const SourceLine: string): string;
var
  UpperLine, Rest: string;
  P, MarkerLength, EndAt: SizeInt;
begin
  StripIfNDefMarker := SourceLine;
  UpperLine := UpperCase(SourceLine);
  P := Pos(IfNDefMarker, UpperLine);
  if P = 0 then
    Exit;

  MarkerLength := Length(IfNDefMarker);
  Rest := Copy(SourceLine, P + MarkerLength, MaxInt);
  EndAt := Pos(EndIfMarker, UpperCase(Rest));
  if EndAt > 0 then
    Rest := Copy(Rest, 1, EndAt - 1);

  StripIfNDefMarker := Copy(SourceLine, 1, P - 1) + Rest;
end;

procedure BuildKernelVisibleLines(const Source: TStrings; const Output: TStrings);
var
  I, ConditionalDepth: LongInt;
  LineText, UpperLine: string;
  HasOpen: Boolean;
begin
  Output.Clear;
  ConditionalDepth := 0;
  for I := 0 to Source.Count - 1 do
  begin
    HasOpen := False;
    LineText := StripIfNDefMarker(Source[I]);
    UpperLine := UpperCase(LineText);

    { Зберігаємо історичний контракт checker-а: умовний блок
      ⟨$IFDEF WSM_KERNEL⟩ ... ⟨$ENDIF⟩ не входить до цього звіту.
      Самі маркери IFNDEF знімаються окремо, як і в попередньому helper. }
    { Маркер і ENDIF на одному рядку - це вбудований блок на кшталт
      "⟨$IFDEF UNIX⟩, BaseUnix⟨$ENDIF⟩;". Такий рядок пропускаємо
      цілком, але глибину НЕ змінюємо, інакше ENDIF уже не прийде й
      решта файла зникне зі звіту. }
    HasOpen := (Pos(IfDefMarker, UpperLine) > 0) or
               (Pos(IfDefUnixMarker, UpperLine) > 0);
    if HasOpen and (Pos(EndIfMarker, UpperLine) > 0) then
      Continue;

    if HasOpen then
    begin
      Inc(ConditionalDepth);
      Continue;
    end;

    if (ConditionalDepth > 0) and (Pos(EndIfMarker, UpperLine) > 0) then
    begin
      Dec(ConditionalDepth);
      Continue;
    end;

    if ConditionalDepth = 0 then
      Output.Add(LineText);
  end;
end;

function StartsWithWord(const Text, WordText: string): Boolean;
var
  S: string;
begin
  S := TrimLeft(Text);
  StartsWithWord := False;
  if Length(S) < Length(WordText) then
    Exit;
  if CompareText(Copy(S, 1, Length(WordText)), WordText) <> 0 then
    Exit;
  if Length(S) = Length(WordText) then
  begin
    StartsWithWord := True;
    Exit;
  end;
  StartsWithWord := not IsIdentifierChar(S[Length(WordText) + 1]);
end;

function IsUnitToken(const Token: string): Boolean;
var
  I: LongInt;
begin
  IsUnitToken := False;
  if Token = '' then
    Exit;
  if not (((Token[1] >= 'A') and (Token[1] <= 'Z')) or
          ((Token[1] >= 'a') and (Token[1] <= 'z')) or
          (Token[1] = '_')) then
    Exit;
  for I := 2 to Length(Token) do
    if not (((Token[I] >= 'A') and (Token[I] <= 'Z')) or
            ((Token[I] >= 'a') and (Token[I] <= 'z')) or
            ((Token[I] >= '0') and (Token[I] <= '9')) or
            (Token[I] = '_') or (Token[I] = '.')) then
      Exit;
  IsUnitToken := True;
end;

procedure AddUsesTokens(const Clause: string; const Dependencies: TStrings);
var
  I, StartAt: SizeInt;
  Token: string;
  C: Char;
begin
  StartAt := 1;
  for I := 1 to Length(Clause) + 1 do
  begin
    if I <= Length(Clause) then
      C := Clause[I]
    else
      C := ',';

    if (C = ',') or (C = ';') then
    begin
      Token := Trim(Copy(Clause, StartAt, I - StartAt));
      Token := StringReplace(Token, #9, '', [rfReplaceAll]);
      Token := StringReplace(Token, ' ', '', [rfReplaceAll]);
      if IsUnitToken(Token) then
        AddUnique(Dependencies, Token);
      StartAt := I + 1;
    end;
  end;
end;

function ExtractUses(const Source: TStrings): TStringList;
var
  VisibleLines: TStringList;
  I, P: LongInt;
  LineText, Clause: string;
  InUses: Boolean;
begin
  ExtractUses := TStringList.Create;
  VisibleLines := TStringList.Create;
  BuildKernelVisibleLines(Source, VisibleLines);
    InUses := False;
    Clause := '';

    for I := 0 to VisibleLines.Count - 1 do
    begin
      LineText := Trim(VisibleLines[I]);

      if not InUses then
      begin
        if StartsWithWord(LineText, 'uses') then
        begin
          InUses := True;
          Clause := Trim(Copy(LineText, 5, MaxInt));
        end;
      end
      else
        Clause := Clause + ' ' + LineText;

      if InUses then
      begin
        P := Pos(';', Clause);
        if P > 0 then
        begin
          AddUsesTokens(Copy(Clause, 1, P - 1), ExtractUses);
          Clause := '';
          InUses := False;
        end;
      end;
    end;
  VisibleLines.Free;
end;

function SourceUsesSysUtils(const Source: TStrings): Boolean;
var
  I: LongInt;
  NamesText: string;
begin
  NamesText := '';
  for I := 0 to Source.Count - 1 do
    NamesText := NamesText + Source[I] + #10;

  for I := Low(SysUtilsNames) to High(SysUtilsNames) do
    if ContainsIdentifier(NamesText, SysUtilsNames[I]) then
    begin
      SourceUsesSysUtils := True;
      Exit;
    end;
  SourceUsesSysUtils := False;
end;

procedure PrintList(const Header: string; const Items: TStrings);
var
  I: LongInt;
begin
  if Items.Count = 0 then
    Exit;
  WriteLn(Header);
  for I := 0 to Items.Count - 1 do
    WriteLn(Items[I]);
end;

function AnalyzeTree(const SourceDir, RootUnit: string): LongInt;
var
  Queue, Seen, Dependencies: TStringList;
  Blockers, Unverified, HostOnly, Vestigial: TStringList;
  SourceLines: TStringList;
  UnitName, FileName, BadUnits, MaybeUnits: string;
  I, J, ModuleCount: LongInt;
  HasRealSysUtils: Boolean;
  Outcome: LongInt;
begin
  Outcome := 2;
  Queue := TStringList.Create;
  Seen := TStringList.Create;
  Blockers := TStringList.Create;
  Unverified := TStringList.Create;
  HostOnly := TStringList.Create;
  Vestigial := TStringList.Create;
  SourceLines := TStringList.Create;
  Queue.Add(RootUnit);
  ModuleCount := 0;
  I := 0;

    while I < Queue.Count do
    begin
      UnitName := Queue[I];
      Inc(I);

      if ListContains(Seen, UnitName) then
        Continue;
      if IsInArray(UnitName, KernelExcludedUnits) then
        Continue;
      Seen.Add(UnitName);

      FileName := IncludeTrailingPathDelimiter(SourceDir) + UnitName + '.pas';
      if not FileExists(FileName) then
        Continue;

      Inc(ModuleCount);
      SourceLines.LoadFromFile(FileName);
      Dependencies := ExtractUses(SourceLines);
      HasRealSysUtils := True;
        if ListContains(Dependencies, 'SysUtils') then
        begin
          HasRealSysUtils := SourceUsesSysUtils(SourceLines);
          if not HasRealSysUtils then
            Vestigial.Add('  ' + UnitName +
              ': SysUtils оголошено, але не вжито');
        end;

        BadUnits := '';
        MaybeUnits := '';
        for J := 0 to Dependencies.Count - 1 do
        begin
          if IsInArray(Dependencies[J], ForbiddenUnits) then
          begin
            if (CompareText(Dependencies[J], 'SysUtils') = 0) and
               not HasRealSysUtils then
              Continue;
            if BadUnits <> '' then
              BadUnits := BadUnits + ' ';
            BadUnits := BadUnits + Dependencies[J];
          end;

          if IsInArray(Dependencies[J], UnverifiedUnits) then
          begin
            if MaybeUnits <> '' then
              MaybeUnits := MaybeUnits + ' ';
            MaybeUnits := MaybeUnits + Dependencies[J];
          end;
        end;

        if BadUnits <> '' then
        begin
          if IsInArray(UnitName, HostOnlyUnits) then
            HostOnly.Add('  ' + UnitName + ': ' + BadUnits)
          else
            Blockers.Add('  ' + UnitName + ': ' + BadUnits);
        end;

        if MaybeUnits <> '' then
          Unverified.Add('  ' + UnitName + ': ' + MaybeUnits);

        for J := 0 to Dependencies.Count - 1 do
          if not ListContains(Seen, Dependencies[J]) and
             not ListContains(Queue, Dependencies[J]) then
            Queue.Add(Dependencies[J]);
      Dependencies.Free;
    end;

    PrintList(
      'KERNEL-PATH-UNVERIFIED: юніт є в базовому RTL, у embedded не перевірено',
      Unverified
    );

    if Vestigial.Count > 0 then
    begin
      PrintList(
        'KERNEL-PATH-VESTIGIAL: SysUtils оголошено, але з нього нічого не вжито',
        Vestigial
      );
      WriteLn('Це не залежність - досить прибрати ім''я з uses.');
      WriteLn;
    end;

    if HostOnly.Count > 0 then
    begin
      PrintList(
        'KERNEL-PATH-HOST-ONLY: ці модулі ядру не потрібні взагалі',
        HostOnly
      );
      WriteLn('Їх не мігрувати, а відчепити від того, хто їх тягне.');
      WriteLn;
    end;

    if Blockers.Count > 0 then
    begin
      WriteLn('KERNEL-PATH-BLOCKERS (', ModuleCount,
        ' модулів у дереві ', RootUnit, ')');
      for J := 0 to Blockers.Count - 1 do
        WriteLn(Blockers[J]);
      WriteLn('Ці модулі тягнуть юніти, яких у ядрі немає.');
      Outcome := 1;
    end
    else if HostOnly.Count > 0 then
    begin
      WriteLn('KERNEL-PATH-PENDING: ', ModuleCount,
        ' модулів у дереві ', RootUnit, '.');
      WriteLn('Мігрувати нічого - лишилось відчепити чуже.');
      Outcome := 2;
    end
    else
    begin
      WriteLn('KERNEL-PATH-OK: ', ModuleCount,
        ' модулів у дереві ', RootUnit, ', чужого немає');
      Outcome := 0;
    end;

  SourceLines.Free;
  Vestigial.Free;
  HostOnly.Free;
  Unverified.Free;
  Blockers.Free;
  Seen.Free;
  Queue.Free;
  AnalyzeTree := Outcome;
end;

procedure AssertSelfTest(Condition: Boolean; const What: string);
begin
  if not Condition then
  begin
    { Раніше raise Exception.Create ловився в кінці програми й друкувався
      як 'wsm-kernel-path-check: selftest failed: ...' з кодом 2. Тепер
      без exceptions - той самий текст у StdErr і той самий код 2. }
    WriteLn(StdErr, 'wsm-kernel-path-check: selftest failed: ', What);
    Halt(2);
  end;
end;

procedure RunSelfTest;
var
  SourceLines, Dependencies: TStringList;
begin
  SourceLines := TStringList.Create;
  SourceLines.Add('unit sample;');
  SourceLines.Add('interface');
  SourceLines.Add('uses');
  SourceLines.Add('  SysUtils,');
  SourceLines.Add('  {$IFDEF WSM_KERNEL}');
  SourceLines.Add('  hidden_kernel_unit,');
  SourceLines.Add('  {$ENDIF}');
  SourceLines.Add('  {$IFNDEF WSM_KERNEL}kept_conditional_unit,{$ENDIF}');
  SourceLines.Add('  vy_frame;');
  SourceLines.Add('implementation');
  SourceLines.Add('uses');
  SourceLines.Add('  BaseUnix;');
  SourceLines.Add('end.');

  Dependencies := ExtractUses(SourceLines);
  AssertSelfTest(Dependencies.Count = 4,
    'reads interface and implementation uses');
  AssertSelfTest(ListContains(Dependencies, 'SysUtils'),
    'keeps unconditional interface dependency');
  AssertSelfTest(ListContains(Dependencies, 'kept_conditional_unit'),
    'preserves IFNDEF dependency contract');
  AssertSelfTest(ListContains(Dependencies, 'vy_frame'),
    'keeps dependency after conditional section');
  AssertSelfTest(ListContains(Dependencies, 'BaseUnix'),
    'reads implementation dependency');
  AssertSelfTest(not ListContains(Dependencies, 'hidden_kernel_unit'),
    'skips IFDEF WSM_KERNEL block');
  Dependencies.Free;

  AssertSelfTest(ContainsIdentifier('begin FileExists(Path); end.', 'FileExists'),
    'recognizes a SysUtils identifier');
  AssertSelfTest(not ContainsIdentifier('begin MyFileExistsSuffix(Path); end.',
    'FileExists'), 'does not match an identifier substring');
  AssertSelfTest(IsInArray('SysUtils', ForbiddenUnits),
    'recognizes forbidden units');
  AssertSelfTest(IsInArray('vy_net', HostOnlyUnits),
    'recognizes host-only modules');
  AssertSelfTest(IsInArray('Math', UnverifiedUnits),
    'keeps unverified units separate from blockers');
  AssertSelfTest(IsInArray('vy_os_host', KernelExcludedUnits),
    'excludes host implementation module');

  WriteLn('wsm_kernel_path_check selftest: PASS (uses clauses and kernel directives)');
  SourceLines.Free;
end;

procedure PrintUsage;
begin
  WriteLn(StdErr, 'Usage: wsm-kernel-path-check [SRC [ROOT_UNIT] | --selftest]');
end;

var
  SourceDir, RootUnit, Arg: string;
  I: LongInt;
begin
  if (ParamCount = 1) and (ParamStr(1) = '--selftest') then
  begin
    RunSelfTest;
    Halt(0);
  end;

  if (ParamCount = 1) and (ParamStr(1) = '--help') then
  begin
    PrintUsage;
    Halt(0);
  end;

  if ParamCount > 2 then
  begin
    PrintUsage;
    Halt(2);
  end;

  SourceDir := DefaultSourceDir;
  RootUnit := DefaultRootUnit;
  if ParamCount >= 1 then
    SourceDir := ParamStr(1);
  if ParamCount >= 2 then
    RootUnit := ParamStr(2);

  if (SourceDir = '') or (RootUnit = '') then
  begin
    PrintUsage;
    Halt(2);
  end;

  Halt(AnalyzeTree(SourceDir, RootUnit));
end.
