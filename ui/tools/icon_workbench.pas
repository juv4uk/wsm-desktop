{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Майстерня значк╕в WSM: HTML-редактор, координатний CSV та матриц╕ override.
  Використову╓ ui/src/vy_icons_data.inc як ╓дине джерело початкових п╕ксел╕в.
  Комп╕ляц╕я з кореня репозитор╕ю:
    fpc -Mobjfpc -Sh -O2 -vewn -oui/build/icon-workbench ui/tools/icon_workbench.pas
}
program icon_workbench;

{$mode objfpc}{$H+}
{$codepage utf8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  Classes, SysUtils, StrUtils;

const
  IconCount = 7;
  IconSize = 32;
  DefaultInclude = 'ui/src/vy_icons_data.inc';
  DefaultOverrideInclude = 'ui/src/vy_icons_overrides.inc';
  DefaultOverrideDir = 'ui/tools/icon-overrides';
  DefaultTemplate = 'ui/tools/icon-editor-template.html';
  DefaultEditorOutput = 'ui/build/icon-editor.html';
  DefaultCsvOutput = 'ui/build/icon-pixels.csv';

  IconKeys: array[0..IconCount - 1] of string = (
    'commander', 'settings', 'taskmgr', 'seed', 'dashboard', 'installer', 'cherry'
  );
  IconNames: array[0..IconCount - 1] of string = (
    #$EB#$CF#$CD#$C1#$CE#$C4#$C5#$D2'', #$EE#$C1#$CC#$C1#$DB#$D4#$D5#$D7#$C1#$CE#$CE#$D1'', #$E4#$C9#$D3#$D0#$C5#$D4#$DE#$C5#$D2'', #$FA#$C5#$D2#$CE#$CF'', #$FD#$C9#$D4#$CF#$CB'', #$B6#$CE#$D3#$D4#$C1#$CC#$D1#$D4#$CF#$D2'', #$F7#$C9#$DB#$CE#$D1''
  );

type
  TIconMatrix = array[0..IconSize - 1] of string;
  TIconMatrices = array[0..IconCount - 1] of TIconMatrix;
  TOverrideFlags = array[0..1, 0..IconCount - 1] of Boolean;
  TOverrideMatrices = array[0..1, 0..IconCount - 1] of TIconMatrix;

var
  FlatIcons, MixedIcons: TIconMatrices;
  OverrideFlags: TOverrideFlags;
  OverrideMatrices: TOverrideMatrices;

procedure Fail(const MessageText: string);
begin
  raise Exception.Create(MessageText);
end;

function MatrixStyleIndex(const Style: string): LongInt;
begin
  if Style = 'flat' then
    Exit(0);
  if Style = 'mixed' then
    Exit(1);
  Fail(#$EE#$C5#$D7#$A6#$C4#$CF#$CD#$C9#$CA' '#$D3#$D4#$C9#$CC#$D8' '#$CD#$C1#$D4#$D2#$C9#$C3#$A6': ' + Style);
  Result := -1;
end;

function IconIndexFromKey(const Key: string): LongInt;
var
  I: LongInt;
begin
  for I := 0 to IconCount - 1 do
    if IconKeys[I] = Key then
      Exit(I);
  Result := -1;
end;

function IconIndexFromName(const Name: string): LongInt;
var
  I: LongInt;
begin
  for I := 0 to IconCount - 1 do
    if IconNames[I] = Name then
      Exit(I);
  Result := -1;
end;

function PascalQuote(const Value: string): string;
begin
  Result := '''' + StringReplace(Value, '''', '''''', [rfReplaceAll]) + '''';
end;

function JsonQuote(const Value: string): string;
var
  I: SizeInt;
  Ch: Char;
begin
  Result := '"';
  for I := 1 to Length(Value) do
  begin
    Ch := Value[I];
    case Ch of
      '"': Result := Result + '\"';
      '\': Result := Result + '\\';
      '<': Result := Result + '\u003c';
      '>': Result := Result + '\u003e';
      '&': Result := Result + '\u0026';
      #8: Result := Result + '\b';
      #9: Result := Result + '\t';
      #10: Result := Result + '\n';
      #12: Result := Result + '\f';
      #13: Result := Result + '\r';
    else
      if Ord(Ch) < 32 then
        Result := Result + '\u' + IntToHex(Ord(Ch), 4)
      else
        Result := Result + Ch;
    end;
  end;
  Result := Result + '"';
end;

function CsvQuote(const Value: string): string;
begin
  Result := '"' + StringReplace(Value, '"', '""', [rfReplaceAll]) + '"';
end;

function PixelLabel(const Ch: Char): string;
begin
  case Ch of
    '#': Result := 'black';
    '.': Result := 'white';
    ' ': Result := 'transparent';
  else
    Fail(#$EE#$C5#$C4#$CF#$D0#$D5#$D3#$D4#$C9#$CD#$C9#$CA' '#$D0#$A6#$CB#$D3#$C5#$CC#$D8': ' + Ch);
    Result := '';
  end;
end;

procedure ValidateMatrix(const Matrix: TIconMatrix);
var
  Y, X: LongInt;
  Row: string;
begin
  for Y := 0 to IconSize - 1 do
  begin
    Row := Matrix[Y];
    if Length(Row) <> IconSize then
      Fail(Format(#$F2#$D1#$C4#$CF#$CB' %d '#$CD#$C1#$A4' %d '#$D3#$C9#$CD#$D7#$CF#$CC#$A6#$D7' '#$DA#$C1#$CD#$A6#$D3#$D4#$D8' %d',
        [Y + 1, Length(Row), IconSize]));
    for X := 1 to IconSize do
      if not (Row[X] in ['#', '.', ' ']) then
        Fail(Format(#$EE#$C5#$C4#$CF#$D0#$D5#$D3#$D4#$C9#$CD#$C9#$CA' '#$D3#$C9#$CD#$D7#$CF#$CC' '#$D5' '#$CB#$CF#$CF#$D2#$C4#$C9#$CE#$C1#$D4#$A6' x=%d, y=%d', [X - 1, Y]));
  end;
end;

procedure LoadMatrixFile(const FileName: string; out Matrix: TIconMatrix);
var
  Lines: TStringList;
  Y: LongInt;
  Row: string;
begin
  Lines := TStringList.Create;
  try
    Lines.LoadFromFile(FileName);
    if (Lines.Count > 0) and (Copy(Lines[0], 1, 3) = #$EF#$BB#$BF) then
    begin
      Row := Lines[0];
      Delete(Row, 1, 3);
      Lines[0] := Row;
    end;
    if (Lines.Count = IconSize + 1) and (Lines[IconSize] = '') then
      Lines.Delete(IconSize);
    if Lines.Count <> IconSize then
      Fail(Format(#$ED#$C1#$D4#$D2#$C9#$C3#$D1' '#$CD#$C1#$A4' %d '#$D2#$D1#$C4#$CB#$A6#$D7'; '#$D0#$CF#$D4#$D2#$A6#$C2#$CE#$CF' '#$D2#$A6#$D7#$CE#$CF' %d', [Lines.Count, IconSize]));
    for Y := 0 to IconSize - 1 do
    begin
      Row := Lines[Y];
      if Length(Row) <> IconSize then
        Fail(Format(#$F2#$D1#$C4#$CF#$CB' %d '#$CD#$C1#$A4' %d '#$D3#$C9#$CD#$D7#$CF#$CC#$A6#$D7'; '#$D0#$CF#$D4#$D2#$A6#$C2#$CE#$CF' %d',
          [Y + 1, Length(Row), IconSize]));
      Matrix[Y] := Row;
    end;
  finally
    Lines.Free;
  end;
  ValidateMatrix(Matrix);
end;

function MatrixText(const Matrix: TIconMatrix): string;
var
  Y: LongInt;
begin
  Result := '';
  for Y := 0 to IconSize - 1 do
    Result := Result + Matrix[Y] + LineEnding;
end;


procedure SaveMatrixFile(const FileName: string; const Matrix: TIconMatrix);
var
  Lines: TStringList;
  Y: LongInt;
begin
  ValidateMatrix(Matrix);
  ForceDirectories(ExtractFileDir(FileName));
  Lines := TStringList.Create;
  try
    for Y := 0 to IconSize - 1 do
      Lines.Add(Matrix[Y]);
    Lines.SaveToFile(FileName);
  finally
    Lines.Free;
  end;
end;

procedure InitMatrices;
var
  I, S, Y: LongInt;
begin
  for I := 0 to IconCount - 1 do
    for Y := 0 to IconSize - 1 do
    begin
      FlatIcons[I][Y] := StringOfChar(' ', IconSize);
      MixedIcons[I][Y] := StringOfChar(' ', IconSize);
      for S := 0 to 1 do
        OverrideMatrices[S, I][Y] := StringOfChar(' ', IconSize);
    end;
  for S := 0 to 1 do
    for I := 0 to IconCount - 1 do
      OverrideFlags[S, I] := False;
end;

procedure LoadCanonicalInclude(const FileName: string);
var
  Lines: TStringList;
  LineText, IconLabel, RowText: string;
  Mode, IconIndex, RowIndex, Y: LongInt;
  OpenBrace, CloseBrace, Quote1, Quote2: SizeInt;
  RowCounts: array[0..1, 0..IconCount - 1] of LongInt;
begin
  Lines := TStringList.Create;
  try
    if not FileExists(FileName) then
      Fail(#$EE#$C5' '#$DA#$CE#$C1#$CA#$C4#$C5#$CE#$CF' '#$CB#$C1#$CE#$CF#$CE#$A6#$DE#$CE#$D5' '#$D4#$C1#$C2#$CC#$C9#$C3#$C0': ' + FileName);
    Lines.LoadFromFile(FileName);
    FillChar(RowCounts, SizeOf(RowCounts), 0);
    Mode := -1;
    IconIndex := -1;
    RowIndex := 0;

    for Y := 0 to Lines.Count - 1 do
    begin
      LineText := Lines[Y];
      if Pos('IconArtDither: array', LineText) > 0 then
      begin
        Mode := 1;
        IconIndex := -1;
        RowIndex := 0;
        Continue;
      end;
      if Pos('IconArt: array', LineText) > 0 then
      begin
        Mode := 0;
        IconIndex := -1;
        RowIndex := 0;
        Continue;
      end;
      if Mode < 0 then
        Continue;

      OpenBrace := Pos('{', LineText);
      CloseBrace := Pos('}', LineText);
      if (Pos('(', LineText) > 0) and (OpenBrace > 0) and (CloseBrace > OpenBrace) then
      begin
        Inc(IconIndex);
        RowIndex := 0;
        if IconIndex >= IconCount then
          Fail(#$F5' '#$CB#$C1#$CE#$CF#$CE#$A6#$DE#$CE#$A6#$CA' '#$D4#$C1#$C2#$CC#$C9#$C3#$A6' '#$DA#$C1#$C2#$C1#$C7#$C1#$D4#$CF' '#$DA#$CE#$C1#$DE#$CB#$A6#$D7'');
        IconLabel := Trim(Copy(LineText, OpenBrace + 1, CloseBrace - OpenBrace - 1));
        if IconLabel <> IconNames[IconIndex] then
          Fail(Format(#$EE#$C5#$D3#$D0#$CF#$C4#$A6#$D7#$C1#$CE#$C1' '#$CE#$C1#$DA#$D7#$C1' '#$DA#$CE#$C1#$DE#$CB#$C1' %d: %s',
            [IconIndex, IconLabel]));
        Continue;
      end;

      if IconIndex < 0 then
        Continue;
      Quote1 := Pos('''', LineText);
      if Quote1 = 0 then
        Continue;
      Quote2 := PosEx('''', LineText, Quote1 + 1);
      if Quote2 = 0 then
        Fail(#$EE#$C5#$DA#$C1#$CB#$D2#$C9#$D4#$C9#$CA' '#$D2#$D1#$C4#$CF#$CB' '#$D5' '#$CB#$C1#$CE#$CF#$CE#$A6#$DE#$CE#$A6#$CA' '#$D4#$C1#$C2#$CC#$C9#$C3#$A6'');
      RowText := Copy(LineText, Quote1 + 1, Quote2 - Quote1 - 1);
      if Length(RowText) <> IconSize then
        Fail(Format(#$EB#$C1#$CE#$CF#$CE#$A6#$DE#$CE#$C9#$CA' '#$D2#$D1#$C4#$CF#$CB' %d '#$DA#$CE#$C1#$DE#$CB#$C1' %s '#$CD#$C1#$A4' '#$DB#$C9#$D2#$C9#$CE#$D5' %d',
          [RowIndex + 1, IconNames[IconIndex], Length(RowText)]));
      if RowIndex >= IconSize then
        Fail(#$F5' '#$CB#$C1#$CE#$CF#$CE#$A6#$DE#$CE#$CF#$CD#$D5' '#$DA#$CE#$C1#$DE#$CB#$D5' '#$DA#$C1#$C2#$C1#$C7#$C1#$D4#$CF' '#$D2#$D1#$C4#$CB#$A6#$D7'');

      if Mode = 0 then
        FlatIcons[IconIndex][RowIndex] := RowText
      else
        MixedIcons[IconIndex][RowIndex] := RowText;

      Inc(RowCounts[Mode, IconIndex]);
      Inc(RowIndex);
    end;
  finally
    Lines.Free;
  end;

  for Y := 0 to IconCount - 1 do
  begin
    if RowCounts[0, Y] <> IconSize then
      Fail(Format(#$F0#$CC#$CF#$D3#$CB#$C9#$CA' '#$DA#$CE#$C1#$DE#$CF#$CB' %s: '#$D2#$D1#$C4#$CB#$A6#$D7' %d '#$DA#$C1#$CD#$A6#$D3#$D4#$D8' %d',
        [IconNames[Y], RowCounts[0, Y], IconSize]));
    if RowCounts[1, Y] <> IconSize then
      Fail(Format(#$FA#$CD#$A6#$DB#$C1#$CE#$C9#$CA' '#$DA#$CE#$C1#$DE#$CF#$CB' %s: '#$D2#$D1#$C4#$CB#$A6#$D7' %d '#$DA#$C1#$CD#$A6#$D3#$D4#$D8' %d',
        [IconNames[Y], RowCounts[1, Y], IconSize]));
  end;
end;

function BuildEditorJson: string;
var
  I, Y: LongInt;
  Differs: Boolean;
begin
  Result := '[';
  for I := 0 to IconCount - 1 do
  begin
    if I > 0 then
      Result := Result + ',';
    Differs := False;
    for Y := 0 to IconSize - 1 do
      if FlatIcons[I][Y] <> MixedIcons[I][Y] then
        Differs := True;

    Result := Result + '{"name":' + JsonQuote(IconNames[I]) + ',"flat":[';
    for Y := 0 to IconSize - 1 do
    begin
      if Y > 0 then
        Result := Result + ',';
      Result := Result + JsonQuote(FlatIcons[I][Y]);
    end;
    Result := Result + '],"mixed":[';
    for Y := 0 to IconSize - 1 do
    begin
      if Y > 0 then
        Result := Result + ',';
      Result := Result + JsonQuote(MixedIcons[I][Y]);
    end;
    if Differs then
      Result := Result + '],"mixed_differs":true}'
    else
      Result := Result + '],"mixed_differs":false}';
  end;
  Result := Result + ']';
end;

procedure WriteEditorHtml(const OutputFile, TemplateFile: string);
var
  Lines: TStringList;
  HtmlText, JsonText: string;
  Position: SizeInt;
begin
  if not FileExists(TemplateFile) then
    Fail(#$EE#$C5' '#$DA#$CE#$C1#$CA#$C4#$C5#$CE#$CF' HTML-'#$DB#$C1#$C2#$CC#$CF#$CE': ' + TemplateFile);
  Lines := TStringList.Create;
  try
    Lines.LoadFromFile(TemplateFile);
    HtmlText := Lines.Text;
  finally
    Lines.Free;
  end;
  Position := Pos('__ICON_DATA__', HtmlText);
  if Position = 0 then
    Fail(#$F5' HTML-'#$DB#$C1#$C2#$CC#$CF#$CE#$A6' '#$CE#$C5#$CD#$C1#$A4' '#$CD#$C1#$D2#$CB#$C5#$D2#$C1' __ICON_DATA__');
  JsonText := BuildEditorJson;
  Delete(HtmlText, Position, Length('__ICON_DATA__'));
  Insert(JsonText, HtmlText, Position);

  if ExtractFileDir(OutputFile) <> '' then
    ForceDirectories(ExtractFileDir(OutputFile));
  Lines := TStringList.Create;
  try
    Lines.Text := HtmlText;
    Lines.SaveToFile(OutputFile);
  finally
    Lines.Free;
  end;
end;

function BuildCsv: string;
var
  I, X, Y: LongInt;
  Changed: LongInt;
begin
  Result := 'icon_index,icon,x,y,flat,mixed,changed' + LineEnding;
  for I := 0 to IconCount - 1 do
    for Y := 0 to IconSize - 1 do
      for X := 0 to IconSize - 1 do
      begin
        if FlatIcons[I][Y][X + 1] <> MixedIcons[I][Y][X + 1] then
          Changed := 1
        else
          Changed := 0;
        Result := Result + IntToStr(I) + ',' + CsvQuote(IconNames[I]) + ',' +
          IntToStr(X) + ',' + IntToStr(Y) + ',' +
          PixelLabel(FlatIcons[I][Y][X + 1]) + ',' +
          PixelLabel(MixedIcons[I][Y][X + 1]) + ',' +
          IntToStr(Changed) + LineEnding;
      end;
end;

procedure WriteTextFile(const FileName, Content: string);
var
  Stream: TFileStream;
  TempName, BackupName: string;
  HadOriginal: Boolean;
begin
  if ExtractFileDir(FileName) <> '' then
    ForceDirectories(ExtractFileDir(FileName));
  TempName := FileName + '.tmp';
  BackupName := FileName + '.bak';
  if FileExists(TempName) then
    DeleteFile(TempName);
  if FileExists(BackupName) then
    DeleteFile(BackupName);

  Stream := TFileStream.Create(TempName, fmCreate);
  try
    if Length(Content) > 0 then
      Stream.WriteBuffer(Content[1], Length(Content));
  finally
    Stream.Free;
  end;

  HadOriginal := FileExists(FileName);
  if HadOriginal and (not RenameFile(FileName, BackupName)) then
  begin
    DeleteFile(TempName);
    Fail(#$EE#$C5' '#$D7#$C4#$C1#$CC#$CF#$D3#$D1' '#$DA#$C2#$C5#$D2#$C5#$C7#$D4#$C9' '#$D0#$CF#$D0#$C5#$D2#$C5#$C4#$CE#$C0' '#$D7#$C5#$D2#$D3#$A6#$C0': ' + FileName);
  end;

  if not RenameFile(TempName, FileName) then
  begin
    if HadOriginal then
      RenameFile(BackupName, FileName);
    DeleteFile(TempName);
    Fail(#$EE#$C5' '#$D7#$C4#$C1#$CC#$CF#$D3#$D1' '#$DA#$C1#$D0#$C9#$D3#$C1#$D4#$C9' '#$C6#$C1#$CA#$CC': ' + FileName);
  end;

  if HadOriginal then
    DeleteFile(BackupName);
end;

procedure LoadExistingOverrides(const Directory: string);
var
  Search: TSearchRec;
  Found: LongInt;
  FileName, Stem, Key, Style: string;
  Dash, IconIndex, StyleIndex: LongInt;
  Matrix: TIconMatrix;
begin
  for StyleIndex := 0 to 1 do
    for IconIndex := 0 to IconCount - 1 do
    begin
      OverrideFlags[StyleIndex, IconIndex] := False;
      for Found := 0 to IconSize - 1 do
        OverrideMatrices[StyleIndex, IconIndex][Found] :=
          StringOfChar(' ', IconSize);
    end;

  if not DirectoryExists(Directory) then
    Exit;

  Found := FindFirst(IncludeTrailingPathDelimiter(Directory) + '*.txt', faAnyFile, Search);
  if Found <> 0 then
    Exit;
  try
    repeat
      if (Search.Attr and faDirectory) = 0 then
      begin
        Stem := ChangeFileExt(Search.Name, '');
        Dash := LastDelimiter('-', Stem);
        if Dash = 0 then
          Fail(#$EE#$C5#$D7#$A6#$C4#$CF#$CD#$C9#$CA' '#$C6#$C1#$CA#$CC' '#$CD#$C1#$D4#$D2#$C9#$C3#$A6': ' + Search.Name);
        Key := Copy(Stem, 1, Dash - 1);
        Style := Copy(Stem, Dash + 1, MaxInt);
        IconIndex := IconIndexFromKey(Key);
        StyleIndex := MatrixStyleIndex(Style);
        if IconIndex < 0 then
          Fail(#$EE#$C5#$D7#$A6#$C4#$CF#$CD#$C9#$CA' '#$CB#$CC#$C0#$DE' '#$DA#$CE#$C1#$DE#$CB#$C1' '#$D5' '#$C6#$C1#$CA#$CC#$A6': ' + Search.Name);
        if OverrideFlags[StyleIndex, IconIndex] then
          Fail(#$E4#$D5#$C2#$CC#$D8' '#$CD#$C1#$D4#$D2#$C9#$C3#$A6' '#$DA#$CE#$C1#$DE#$CB#$C1': ' + Search.Name);
        FileName := IncludeTrailingPathDelimiter(Directory) + Search.Name;
        LoadMatrixFile(FileName, Matrix);
        OverrideMatrices[StyleIndex, IconIndex] := Matrix;
        OverrideFlags[StyleIndex, IconIndex] := True;
      end;
    until FindNext(Search) <> 0;
  finally
    FindClose(Search);
  end;
end;

function BuildPascalOverrideInclude: string;
var
  Lines: TStringList;
  I, Y: LongInt;
begin
  Lines := TStringList.Create;
  try
    Lines.Add('{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }');
    Lines.Add('{ '#$F3#$D4#$D7#$CF#$D2#$C5#$CE#$CF' ui/tools/icon_workbench.pas; '#$CE#$C5' '#$D2#$C5#$C4#$C1#$C7#$D5#$D7#$C1#$D4#$C9' '#$D7#$D2#$D5#$DE#$CE#$D5'. }');
    for I := 0 to IconCount - 1 do
    begin
      if OverrideFlags[0, I] then
      begin
        Lines.Add(Format('IconUserFlatEnabled[%d] := True;', [I]));
        for Y := 0 to IconSize - 1 do
          Lines.Add(Format('IconUserFlatRows[%d, %d] := %s;',
            [I, Y, PascalQuote(OverrideMatrices[0, I][Y])]));
      end;
      if OverrideFlags[1, I] then
      begin
        Lines.Add(Format('IconUserMixedEnabled[%d] := True;', [I]));
        for Y := 0 to IconSize - 1 do
          Lines.Add(Format('IconUserMixedRows[%d, %d] := %s;',
            [I, Y, PascalQuote(OverrideMatrices[1, I][Y])]));
      end;
    end;
    Result := Lines.Text;
  finally
    Lines.Free;
  end;
end;

function OverrideFileName(const Directory, Key, Style: string): string;
begin
  Result := IncludeTrailingPathDelimiter(Directory) + Key + '-' + Style + '.txt';
end;

procedure ApplyLoadedOverridesToCanonical(const Directory: string);
var
  I, Y: LongInt;
begin
  LoadExistingOverrides(Directory);
  for I := 0 to IconCount - 1 do
    for Y := 0 to IconSize - 1 do
    begin
      if OverrideFlags[0, I] then
        FlatIcons[I][Y] := OverrideMatrices[0, I][Y];
      if OverrideFlags[1, I] then
        MixedIcons[I][Y] := OverrideMatrices[1, I][Y];
    end;
end;


procedure ApplyOverride(const MatrixFile, Key, Style, Directory: string;
  GenerateInclude: Boolean);
var
  IconIndex, StyleIndex, RowIndex: LongInt;
  Matrix: TIconMatrix;
  Target, PreviousText, IncludeText: string;
  HadPrevious: Boolean;
  Lines: TStringList;
begin
  IconIndex := IconIndexFromKey(Key);
  if IconIndex < 0 then
    Fail(#$EE#$C5#$D7#$A6#$C4#$CF#$CD#$C9#$CA' '#$CB#$CC#$C0#$DE' '#$DA#$CE#$C1#$DE#$CB#$C1': ' + Key);
  StyleIndex := MatrixStyleIndex(Style);
  LoadMatrixFile(MatrixFile, Matrix);
  LoadExistingOverrides(Directory);

  OverrideMatrices[StyleIndex, IconIndex] := Matrix;
  OverrideFlags[StyleIndex, IconIndex] := True;
  if GenerateInclude then
    IncludeText := BuildPascalOverrideInclude;

  Target := OverrideFileName(Directory, Key, Style);
  HadPrevious := FileExists(Target);
  PreviousText := '';
  if HadPrevious then
  begin
    Lines := TStringList.Create;
    try
      Lines.LoadFromFile(Target);
      PreviousText := Lines.Text;
    finally
      Lines.Free;
    end;
  end;

  ForceDirectories(Directory);
  WriteTextFile(Target, MatrixText(Matrix));

  if GenerateInclude then
  begin
    try
      WriteTextFile(DefaultOverrideInclude, IncludeText);
    except
      if HadPrevious then
        WriteTextFile(Target, PreviousText)
      else
        DeleteFile(Target);
      raise;
    end;
  end;
end;

procedure ResetOverride(const Key, Style, Directory: string;
  GenerateInclude: Boolean);
var
  IconIndex, StyleIndex, RowIndex: LongInt;
  Target, PreviousText, IncludeText: string;
  HadPrevious: Boolean;
  Lines: TStringList;
begin
  IconIndex := IconIndexFromKey(Key);
  if IconIndex < 0 then
    Fail(#$EE#$C5#$D7#$A6#$C4#$CF#$CD#$C9#$CA' '#$CB#$CC#$C0#$DE' '#$DA#$CE#$C1#$DE#$CB#$C1': ' + Key);
  StyleIndex := MatrixStyleIndex(Style);
  LoadExistingOverrides(Directory);
  Target := OverrideFileName(Directory, Key, Style);
  HadPrevious := FileExists(Target);
  PreviousText := '';
  if HadPrevious then
  begin
    Lines := TStringList.Create;
    try
      Lines.LoadFromFile(Target);
      PreviousText := Lines.Text;
    finally
      Lines.Free;
    end;
  end;

  OverrideFlags[StyleIndex, IconIndex] := False;
  for RowIndex := 0 to IconSize - 1 do
    OverrideMatrices[StyleIndex, IconIndex][RowIndex] :=
      StringOfChar(' ', IconSize);
  if GenerateInclude then
    IncludeText := BuildPascalOverrideInclude;

  if HadPrevious and (not DeleteFile(Target)) then
    Fail(#$EE#$C5' '#$D7#$C4#$C1#$CC#$CF#$D3#$D1' '#$D7#$C9#$C4#$C1#$CC#$C9#$D4#$C9' override: ' + Target);

  if GenerateInclude then
  begin
    try
      WriteTextFile(DefaultOverrideInclude, IncludeText);
    except
      if HadPrevious then
        WriteTextFile(Target, PreviousText);
      raise;
    end;
  end;
end;

procedure SelfTest;
var
  Matrix: TIconMatrix;
  Y: LongInt;
  JsonText, CsvText, PascalText: string;
begin
  InitMatrices;
  LoadCanonicalInclude(DefaultInclude);
  for Y := 0 to IconSize - 1 do
    Matrix[Y] := StringOfChar('#', IconSize);
  ValidateMatrix(Matrix);
  Matrix[0] := StringOfChar('.', IconSize);
  ValidateMatrix(Matrix);
  try
    Matrix[0] := StringOfChar('@', IconSize);
    ValidateMatrix(Matrix);
    Fail(#$F3#$C1#$CD#$CF#$D4#$C5#$D3#$D4' '#$D0#$D2#$C9#$CA#$CE#$D1#$D7' '#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C9#$CA' '#$D3#$C9#$CD#$D7#$CF#$CC'');
  except
    on E: Exception do
      if Pos(#$EE#$C5#$C4#$CF#$D0#$D5#$D3#$D4#$C9#$CD#$C9#$CA' '#$D3#$C9#$CD#$D7#$CF#$CC'', E.Message) = 0 then
        raise;
  end;
  Matrix[0] := StringOfChar('#', IconSize);

  JsonText := BuildEditorJson;
  if Pos('"name":' + JsonQuote(IconNames[0]), JsonText) = 0 then
    Fail('JSON '#$D2#$C5#$C4#$C1#$CB#$D4#$CF#$D2#$C1' '#$CE#$C5' '#$CD#$A6#$D3#$D4#$C9#$D4#$D8' '#$D0#$C5#$D2#$DB#$CF#$C7#$CF' '#$DA#$CE#$C1#$DE#$CB#$C1'');
  if Pos('"mixed_differs":', JsonText) = 0 then
    Fail('JSON '#$D2#$C5#$C4#$C1#$CB#$D4#$CF#$D2#$C1' '#$CE#$C5' '#$CD#$A6#$D3#$D4#$C9#$D4#$D8' '#$D2#$A6#$DA#$CE#$C9#$C3#$C0' '#$D3#$D4#$C9#$CC#$A6#$D7'');

  CsvText := BuildCsv;
  if Pos('icon_index,icon,x,y,flat,mixed,changed', CsvText) <> 1 then
    Fail('CSV '#$CD#$C1#$A4' '#$CE#$C5#$D0#$D2#$C1#$D7#$C9#$CC#$D8#$CE#$C9#$CA' '#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CF#$CB'');
  if Pos('0,"'#$EB#$CF#$CD#$C1#$CE#$C4#$C5#$D2'",0,0,', CsvText) = 0 then
    Fail('CSV '#$CE#$C5' '#$CD#$A6#$D3#$D4#$C9#$D4#$D8' '#$D0#$CF#$DE#$C1#$D4#$CB#$CF#$D7#$D5' '#$CB#$CF#$CF#$D2#$C4#$C9#$CE#$C1#$D4#$D5' '#$D0#$C5#$D2#$DB#$CF#$C7#$CF' '#$DA#$CE#$C1#$DE#$CB#$C1'');
  if Pos('6,"'#$F7#$C9#$DB#$CE#$D1'",31,31,', CsvText) = 0 then
    Fail('CSV '#$CE#$C5' '#$CD#$A6#$D3#$D4#$C9#$D4#$D8' '#$CF#$D3#$D4#$C1#$CE#$CE#$C0' '#$CB#$CF#$CF#$D2#$C4#$C9#$CE#$C1#$D4#$D5' '#$CF#$D3#$D4#$C1#$CE#$CE#$D8#$CF#$C7#$CF' '#$DA#$CE#$C1#$DE#$CB#$C1'');

  FillChar(OverrideFlags, SizeOf(OverrideFlags), 0);
  OverrideFlags[1, 0] := True;
  OverrideMatrices[1, 0] := Matrix;
  PascalText := BuildPascalOverrideInclude;
  if Pos('IconUserMixedEnabled[0] := True;', PascalText) = 0 then
    Fail('Pascal include '#$CE#$C5' '#$CD#$A6#$D3#$D4#$C9#$D4#$D8' '#$D0#$D2#$C1#$D0#$CF#$D2' '#$DA#$CD#$A6#$DB#$C1#$CE#$CF#$C7#$CF' override');

  WriteLn('icon_workbench selftest: OK');
end;

procedure PrintUsage;
begin
  WriteLn(#$ED#$C1#$CA#$D3#$D4#$C5#$D2#$CE#$D1' '#$DA#$CE#$C1#$DE#$CB#$A6#$D7' WSM (FPC)');
  WriteLn('  --editor-html [PATH]                    '#$D3#$D4#$D7#$CF#$D2#$C9#$D4#$C9' '#$CF#$C6#$CC#$C1#$CA#$CE'-'#$D2#$C5#$C4#$C1#$CB#$D4#$CF#$D2' HTML');
  WriteLn('  --pixels-csv PATH                       '#$C5#$CB#$D3#$D0#$CF#$D2#$D4#$D5#$D7#$C1#$D4#$C9' '#$CB#$CF#$CF#$D2#$C4#$C9#$CE#$C1#$D4#$C9' '#$D0#$A6#$CB#$D3#$C5#$CC#$A6#$D7'');
  WriteLn('  --apply-matrix FILE --icon KEY --style flat|mixed [--generate] [--dry-run]');
  WriteLn('  --reset-override --icon KEY --style flat|mixed [--generate] [--dry-run]');
  WriteLn('  --override-dir DIR                      '#$CB#$C1#$D4#$C1#$CC#$CF#$C7' sidecar-'#$CD#$C1#$D4#$D2#$C9#$C3#$D8'');
  WriteLn('  --selftest                              '#$D3#$C1#$CD#$CF#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C1' '#$C2#$C5#$DA' '#$DA#$C1#$D0#$C9#$D3#$D5'');
  WriteLn(#$EB#$CC#$C0#$DE#$A6': commander settings taskmgr seed dashboard installer cherry');
end;

procedure Run;
var
  I, IconIndex, StyleIndex: LongInt;
  Matrix: TIconMatrix;
  Action, InputFile, OutputFile, IconKey, Style, OverrideDir: string;
  GenerateInclude, DryRun: Boolean;
begin
  Action := '';
  InputFile := '';
  OutputFile := '';
  IconKey := '';
  Style := '';
  OverrideDir := DefaultOverrideDir;
  GenerateInclude := False;
  DryRun := False;

  I := 1;
  while I <= ParamCount do
  begin
    if ParamStr(I) = '--editor-html' then
    begin
      Action := 'editor';
      OutputFile := DefaultEditorOutput;
      if (I < ParamCount) and (Copy(ParamStr(I + 1), 1, 2) <> '--') then
      begin
        Inc(I);
        OutputFile := ParamStr(I);
      end;
    end
    else if ParamStr(I) = '--pixels-csv' then
    begin
      Action := 'csv';
      if I = ParamCount then
        Fail('--pixels-csv '#$D0#$CF#$D4#$D2#$C5#$C2#$D5#$A4' '#$DB#$CC#$D1#$C8'');
      Inc(I);
      OutputFile := ParamStr(I);
    end
    else if ParamStr(I) = '--apply-matrix' then
    begin
      Action := 'apply';
      if I = ParamCount then
        Fail('--apply-matrix '#$D0#$CF#$D4#$D2#$C5#$C2#$D5#$A4' '#$DB#$CC#$D1#$C8'');
      Inc(I);
      InputFile := ParamStr(I);
    end
    else if ParamStr(I) = '--reset-override' then
      Action := 'reset'
    else if ParamStr(I) = '--icon' then
    begin
      if I = ParamCount then
        Fail('--icon '#$D0#$CF#$D4#$D2#$C5#$C2#$D5#$A4' '#$CB#$CC#$C0#$DE'');
      Inc(I);
      IconKey := ParamStr(I);
    end
    else if ParamStr(I) = '--style' then
    begin
      if I = ParamCount then
        Fail('--style '#$D0#$CF#$D4#$D2#$C5#$C2#$D5#$A4' flat '#$C1#$C2#$CF' mixed');
      Inc(I);
      Style := ParamStr(I);
    end
    else if ParamStr(I) = '--override-dir' then
    begin
      if I = ParamCount then
        Fail('--override-dir '#$D0#$CF#$D4#$D2#$C5#$C2#$D5#$A4' '#$DB#$CC#$D1#$C8'');
      Inc(I);
      OverrideDir := ParamStr(I);
    end
    else if ParamStr(I) = '--generate' then
      GenerateInclude := True
    else if ParamStr(I) = '--dry-run' then
      DryRun := True
    else if ParamStr(I) = '--selftest' then
      Action := 'selftest'
    else if (ParamStr(I) = '--help') or (ParamStr(I) = '-h') then
    begin
      PrintUsage;
      Exit;
    end
    else
      Fail(#$EE#$C5#$D7#$A6#$C4#$CF#$CD#$C9#$CA' '#$C1#$D2#$C7#$D5#$CD#$C5#$CE#$D4': ' + ParamStr(I));
    Inc(I);
  end;

  if Action = '' then
  begin
    PrintUsage;
    Exit;
  end;

  if Action = 'selftest' then
  begin
    SelfTest;
    Exit;
  end;

  InitMatrices;
  LoadCanonicalInclude(DefaultInclude);

  if Action = 'editor' then
  begin
    if DryRun or GenerateInclude or (IconKey <> '') or (Style <> '') then
      Fail('--editor-html '#$CE#$C5' '#$D0#$CF#$A4#$C4#$CE#$D5#$A4#$D4#$D8#$D3#$D1' '#$DA' '#$D0#$C1#$D2#$C1#$CD#$C5#$D4#$D2#$C1#$CD#$C9' '#$CD#$C1#$D4#$D2#$C9#$C3#$A6'');
    ApplyLoadedOverridesToCanonical(OverrideDir);
    WriteEditorHtml(OutputFile, DefaultTemplate);
    WriteLn(#$F2#$C5#$C4#$C1#$CB#$D4#$CF#$D2' '#$D3#$D4#$D7#$CF#$D2#$C5#$CE#$CF': ', OutputFile);
  end
  else if Action = 'csv' then
  begin
    if DryRun or GenerateInclude or (IconKey <> '') or (Style <> '') then
      Fail('--pixels-csv '#$CE#$C5' '#$D0#$CF#$A4#$C4#$CE#$D5#$A4#$D4#$D8#$D3#$D1' '#$DA' '#$D0#$C1#$D2#$C1#$CD#$C5#$D4#$D2#$C1#$CD#$C9' '#$CD#$C1#$D4#$D2#$C9#$C3#$A6'');
    ApplyLoadedOverridesToCanonical(OverrideDir);
    WriteTextFile(OutputFile, BuildCsv);
    WriteLn('CSV '#$D3#$D4#$D7#$CF#$D2#$C5#$CE#$CF': ', OutputFile);
  end
  else if Action = 'apply' then
  begin
    if (IconKey = '') or (Style = '') then
      Fail('--apply-matrix '#$D0#$CF#$D4#$D2#$C5#$C2#$D5#$A4' --icon '#$A6' --style');
    if IconIndexFromKey(IconKey) < 0 then
      Fail(#$EE#$C5#$D7#$A6#$C4#$CF#$CD#$C9#$CA' '#$CB#$CC#$C0#$DE' '#$DA#$CE#$C1#$DE#$CB#$C1': ' + IconKey);
    if DryRun then
    begin
      LoadMatrixFile(InputFile, Matrix);
      LoadExistingOverrides(OverrideDir);
      IconIndex := IconIndexFromKey(IconKey);
      StyleIndex := MatrixStyleIndex(Style);
      OverrideFlags[StyleIndex, IconIndex] := True;
      OverrideMatrices[StyleIndex, IconIndex] := Matrix;
      BuildPascalOverrideInclude;
      WriteLn(#$ED#$C1#$D4#$D2#$C9#$C3#$D1' '#$CB#$CF#$D2#$C5#$CB#$D4#$CE#$C1'; '#$D6#$CF#$C4#$C5#$CE' '#$C6#$C1#$CA#$CC' '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C5#$CE#$CF'.');
    end
    else
    begin
      ApplyOverride(InputFile, IconKey, Style, OverrideDir, GenerateInclude);
      WriteLn(#$ED#$C1#$D4#$D2#$C9#$C3#$C0' '#$DA#$C1#$D3#$D4#$CF#$D3#$CF#$D7#$C1#$CE#$CF': ', OverrideFileName(OverrideDir, IconKey, Style));
    end;
  end
  else if Action = 'reset' then
  begin
    if (IconKey = '') or (Style = '') then
      Fail('--reset-override '#$D0#$CF#$D4#$D2#$C5#$C2#$D5#$A4' --icon '#$A6' --style');
    if IconIndexFromKey(IconKey) < 0 then
      Fail(#$EE#$C5#$D7#$A6#$C4#$CF#$CD#$C9#$CA' '#$CB#$CC#$C0#$DE' '#$DA#$CE#$C1#$DE#$CB#$C1': ' + IconKey);
    if DryRun then
    begin
      LoadExistingOverrides(OverrideDir);
      IconIndex := IconIndexFromKey(IconKey);
      StyleIndex := MatrixStyleIndex(Style);
      OverrideFlags[StyleIndex, IconIndex] := False;
      BuildPascalOverrideInclude;
      WriteLn('Override '#$C2#$D5#$C4#$C5' '#$D3#$CB#$C9#$CE#$D5#$D4#$CF'; '#$D6#$CF#$C4#$C5#$CE' '#$C6#$C1#$CA#$CC' '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C5#$CE#$CF'.');
    end
    else
    begin
      ResetOverride(IconKey, Style, OverrideDir, GenerateInclude);
      WriteLn('Override '#$D3#$CB#$C9#$CE#$D5#$D4#$CF': ', OverrideFileName(OverrideDir, IconKey, Style));
    end;
  end;

  if GenerateInclude and ((Action = 'apply') or (Action = 'reset')) then
    WriteLn('Pascal include '#$CF#$CE#$CF#$D7#$CC#$C5#$CE#$CF': ', DefaultOverrideInclude);
end;

begin
  try
    Run;
  except
    on E: Exception do
    begin
      WriteLn(StdErr, 'icon_workbench: ', E.Message);
      Halt(1);
    end;
  end;
end.
