{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Перев╕ря╓ дерево залежностей UI-модул╕в для ядрово╖ зб╕рки. }
program wsm_kernel_path_check;

{$mode objfpc}{$H+}{$codepage utf8}

uses
  SysUtils, Classes;

const
  DefaultSourceDir = 'ui/src';
  DefaultRootUnit = 'vy_scene';

  ForbiddenUnits: array[0..7] of string = (
    'SysUtils', 'Classes', 'BaseUnix', 'Sockets',
    'ctypes', 'DateUtils', 'fpjson', 'jsonparser'
  );
  UnverifiedUnits: array[0..0] of string = ('Math');
  HostOnlyUnits: array[0..2] of string = (
    'vy_net', 'vy_shepherd', 'vy_desk_packages'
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
  { Ядро збира╓ться з -Tembedded, тобто НЕ UNIX. Тому все п╕д
    {$IFDEF UNIX} у зб╕рку ядра не входить, ╕ звати BaseUnix у
    vy_shepherd перешкодою - неправда. Обробля╓мо так само, як
    IFDEF WSM_KERNEL. }
  IfDefUnixMarker = '{$IFDEF UNIX}';
  EndIfMarker = '{$ENDIF}';

function IsIdentifierChar(C: Char): Boolean;
begin
  Result := ((C >= 'A') and (C <= 'Z')) or
    ((C >= 'a') and (C <= 'z')) or
    ((C >= '0') and (C <= '9')) or (C = '_');
end;

function ContainsIdentifier(const Source, Identifier: string): Boolean;
var
  P, StartAt: SizeInt;
begin
  Result := False;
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
        Exit(True);
      if not IsIdentifierChar(Source[P + Length(Identifier)]) then
        Exit(True);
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
      Exit(True);
  Result := False;
end;

function ListContains(const Values: TStrings; const Value: string): Boolean;
var
  I: LongInt;
begin
  for I := 0 to Values.Count - 1 do
    if CompareText(Values[I], Value) = 0 then
      Exit(True);
  Result := False;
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
  Result := SourceLine;
  UpperLine := UpperCase(SourceLine);
  P := Pos(IfNDefMarker, UpperLine);
  if P = 0 then
    Exit;

  MarkerLength := Length(IfNDefMarker);
  Rest := Copy(SourceLine, P + MarkerLength, MaxInt);
  EndAt := Pos(EndIfMarker, UpperCase(Rest));
  if EndAt > 0 then
    Rest := Copy(Rest, 1, EndAt - 1);

  Result := Copy(SourceLine, 1, P - 1) + Rest;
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

    { Збер╕га╓мо ╕сторичний контракт checker-а: умовний блок
      {$IFDEF WSM_KERNEL} ... {$ENDIF} не входить до цього зв╕ту.
      Сам╕ маркери IFNDEF зн╕маються окремо, як ╕ в попередньому helper. }
    { Маркер ╕ ENDIF на одному рядку - це вбудований блок на кшталт
      "{$IFDEF UNIX}, BaseUnix{$ENDIF};". Такий рядок пропуска╓мо
      ц╕лком, але глибину НЕ зм╕ню╓мо, ╕накше ENDIF уже не прийде й
      решта файла зникне з╕ зв╕ту. }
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
  Result := False;
  if Length(S) < Length(WordText) then
    Exit;
  if CompareText(Copy(S, 1, Length(WordText)), WordText) <> 0 then
    Exit;
  if Length(S) = Length(WordText) then
    Exit(True);
  Result := not IsIdentifierChar(S[Length(WordText) + 1]);
end;

function IsUnitToken(const Token: string): Boolean;
var
  I: LongInt;
begin
  Result := False;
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
  Result := True;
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
  Result := TStringList.Create;
  VisibleLines := TStringList.Create;
  try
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
          AddUsesTokens(Copy(Clause, 1, P - 1), Result);
          Clause := '';
          InUses := False;
        end;
      end;
    end;
  finally
    VisibleLines.Free;
  end;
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
      Exit(True);
  Result := False;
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
begin
  Result := 2;
  Queue := TStringList.Create;
  Seen := TStringList.Create;
  Blockers := TStringList.Create;
  Unverified := TStringList.Create;
  HostOnly := TStringList.Create;
  Vestigial := TStringList.Create;
  SourceLines := TStringList.Create;
  try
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
      try
        HasRealSysUtils := True;
        if ListContains(Dependencies, 'SysUtils') then
        begin
          HasRealSysUtils := SourceUsesSysUtils(SourceLines);
          if not HasRealSysUtils then
            Vestigial.Add('  ' + UnitName +
              ': SysUtils '#$CF#$C7#$CF#$CC#$CF#$DB#$C5#$CE#$CF', '#$C1#$CC#$C5' '#$CE#$C5' '#$D7#$D6#$C9#$D4#$CF);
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
      finally
        Dependencies.Free;
      end;
    end;

    PrintList(
      'KERNEL-PATH-UNVERIFIED: '#$C0#$CE#$A6#$D4' '#$A4' '#$D7' '#$C2#$C1#$DA#$CF#$D7#$CF#$CD#$D5' RTL, '#$D5' embedded '#$CE#$C5' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$C5#$CE#$CF,
      Unverified
    );

    if Vestigial.Count > 0 then
    begin
      PrintList(
        'KERNEL-PATH-VESTIGIAL: SysUtils '#$CF#$C7#$CF#$CC#$CF#$DB#$C5#$CE#$CF', '#$C1#$CC#$C5' '#$DA' '#$CE#$D8#$CF#$C7#$CF' '#$CE#$A6#$DE#$CF#$C7#$CF' '#$CE#$C5' '#$D7#$D6#$C9#$D4#$CF,
        Vestigial
      );
      WriteLn(#$E3#$C5' '#$CE#$C5' '#$DA#$C1#$CC#$C5#$D6#$CE#$A6#$D3#$D4#$D8' '#$2D' '#$C4#$CF#$D3#$C9#$D4#$D8' '#$D0#$D2#$C9#$C2#$D2#$C1#$D4#$C9' '#$A6#$CD''''''#$D1' '#$DA' uses.');
      WriteLn;
    end;

    if HostOnly.Count > 0 then
    begin
      PrintList(
        'KERNEL-PATH-HOST-ONLY: '#$C3#$A6' '#$CD#$CF#$C4#$D5#$CC#$A6' '#$D1#$C4#$D2#$D5' '#$CE#$C5' '#$D0#$CF#$D4#$D2#$A6#$C2#$CE#$A6' '#$D7#$DA#$C1#$C7#$C1#$CC#$A6,
        HostOnly
      );
      WriteLn(#$B7#$C8' '#$CE#$C5' '#$CD#$A6#$C7#$D2#$D5#$D7#$C1#$D4#$C9', '#$C1' '#$D7#$A6#$C4#$DE#$C5#$D0#$C9#$D4#$C9' '#$D7#$A6#$C4' '#$D4#$CF#$C7#$CF', '#$C8#$D4#$CF' '#$A7#$C8' '#$D4#$D1#$C7#$CE#$C5'.');
      WriteLn;
    end;

    if Blockers.Count > 0 then
    begin
      WriteLn('KERNEL-PATH-BLOCKERS (', ModuleCount,
        ' '#$CD#$CF#$C4#$D5#$CC#$A6#$D7' '#$D5' '#$C4#$C5#$D2#$C5#$D7#$A6' ', RootUnit, ')');
      for J := 0 to Blockers.Count - 1 do
        WriteLn(Blockers[J]);
      WriteLn(#$E3#$A6' '#$CD#$CF#$C4#$D5#$CC#$A6' '#$D4#$D1#$C7#$CE#$D5#$D4#$D8' '#$C0#$CE#$A6#$D4#$C9', '#$D1#$CB#$C9#$C8' '#$D5' '#$D1#$C4#$D2#$A6' '#$CE#$C5#$CD#$C1#$A4'.');
      Exit(1);
    end;

    if HostOnly.Count > 0 then
    begin
      WriteLn('KERNEL-PATH-PENDING: ', ModuleCount,
        ' '#$CD#$CF#$C4#$D5#$CC#$A6#$D7' '#$D5' '#$C4#$C5#$D2#$C5#$D7#$A6' ', RootUnit, '.');
      WriteLn(#$ED#$A6#$C7#$D2#$D5#$D7#$C1#$D4#$C9' '#$CE#$A6#$DE#$CF#$C7#$CF' '#$2D' '#$CC#$C9#$DB#$C9#$CC#$CF#$D3#$D8' '#$D7#$A6#$C4#$DE#$C5#$D0#$C9#$D4#$C9' '#$DE#$D5#$D6#$C5'.');
      Exit(2);
    end;

    WriteLn('KERNEL-PATH-OK: ', ModuleCount,
      ' '#$CD#$CF#$C4#$D5#$CC#$A6#$D7' '#$D5' '#$C4#$C5#$D2#$C5#$D7#$A6' ', RootUnit, ', '#$DE#$D5#$D6#$CF#$C7#$CF' '#$CE#$C5#$CD#$C1#$A4);
    Result := 0;
  finally
    SourceLines.Free;
    Vestigial.Free;
    HostOnly.Free;
    Unverified.Free;
    Blockers.Free;
    Seen.Free;
    Queue.Free;
  end;
end;

procedure AssertSelfTest(Condition: Boolean; const What: string);
begin
  if not Condition then
    raise Exception.Create('selftest failed: ' + What);
end;

procedure RunSelfTest;
var
  SourceLines, Dependencies: TStringList;
begin
  SourceLines := TStringList.Create;
  try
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
    try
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
    finally
      Dependencies.Free;
    end;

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
  finally
    SourceLines.Free;
  end;
end;

procedure PrintUsage;
begin
  WriteLn(StdErr, 'Usage: wsm-kernel-path-check [SRC [ROOT_UNIT] | --selftest]');
end;

var
  SourceDir, RootUnit, Arg: string;
  I: LongInt;
begin
  try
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
  except
    on E: Exception do
    begin
      WriteLn(StdErr, 'wsm-kernel-path-check: ', E.Message);
      Halt(2);
    end;
  end;
end.
