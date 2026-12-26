{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Майстерня значків WSM: HTML-редактор, координатний CSV та матриці override.
  Використовує ui/src/vy_icons_data.inc як єдине джерело початкових пікселів.
  Компіляція з кореня репозиторію:
    fpc -Mfpc -Sh -O2 -vewn -oui/build/icon-workbench ui/tools/icon_workbench.pas
}
program icon_workbench;

{$mode fpc}{$H+}{$CODEPAGE UTF8}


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
    'Командер', 'Налаштування', 'Диспетчер', 'Зерно', 'Щиток', 'Інсталятор', 'Вишня'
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

{ Порівняння підписів ПОБАЙТОВО: обидва боки - KOI8-U, а звичайне
  порівняння рядків у FPC проходить через кодову сторінку й псує літери,
  коли в одного боку вона задана, а в другого - ні. }
function SameBytes(const A, B: string): Boolean;
begin
  if Length(A) <> Length(B) then
    Exit(False);
  SameBytes := (Length(A) = 0) or (CompareByte(A[1], B[1], Length(A)) = 0);
end;

procedure Fail(const MessageText: string);
begin
  WriteLn(StdErr, 'icon_workbench: ', MessageText);
  Halt(1);
end;

function MatrixStyleIndex(const Style: string): LongInt;
begin
  if Style = 'flat' then
    Exit(0);
  if Style = 'mixed' then
    Exit(1);
  Fail('Невідомий стиль матриці: ' + Style);
  MatrixStyleIndex := -1;
end;

function IconIndexFromKey(const Key: string): LongInt;
var
  I: LongInt;
begin
  for I := 0 to IconCount - 1 do
    if IconKeys[I] = Key then
      Exit(I);
  IconIndexFromKey := -1;
end;

function IconIndexFromName(const Name: string): LongInt;
var
  I: LongInt;
begin
  for I := 0 to IconCount - 1 do
    if IconNames[I] = Name then
      Exit(I);
  IconIndexFromName := -1;
end;

function PascalQuote(const Value: string): string;
begin
  PascalQuote := '''' + StringReplace(Value, '''', '''''', [rfReplaceAll]) + '''';
end;

function JsonQuote(const Value: string): string;
var
  I: SizeInt;
  Ch: Char;
begin
  JsonQuote := '"';
  for I := 1 to Length(Value) do
  begin
    Ch := Value[I];
    case Ch of
      '"': JsonQuote := JsonQuote + '\"';
      '\': JsonQuote := JsonQuote + '\\';
      '<': JsonQuote := JsonQuote + '\u003c';
      '>': JsonQuote := JsonQuote + '\u003e';
      '&': JsonQuote := JsonQuote + '\u0026';
      #8: JsonQuote := JsonQuote + '\b';
      #9: JsonQuote := JsonQuote + '\t';
      #10: JsonQuote := JsonQuote + '\n';
      #12: JsonQuote := JsonQuote + '\f';
      #13: JsonQuote := JsonQuote + '\r';
    else
      if Ord(Ch) < 32 then
        JsonQuote := JsonQuote + '\u' + IntToHex(Ord(Ch), 4)
      else
        JsonQuote := JsonQuote + Ch;
    end;
  end;
  JsonQuote := JsonQuote + '"';
end;

function CsvQuote(const Value: string): string;
begin
  CsvQuote := '"' + StringReplace(Value, '"', '""', [rfReplaceAll]) + '"';
end;

function PixelLabel(const Ch: Char): string;
begin
  case Ch of
    '#': PixelLabel := 'black';
    '.': PixelLabel := 'white';
    ' ': PixelLabel := 'transparent';
  else
    Fail('Недопустимий піксель: ' + Ch);
    PixelLabel := '';
  end;
end;

function ValidateMatrix(const Matrix: TIconMatrix; var Err: string): Boolean;
var
  Y, X: LongInt;
  Row: string;
begin
  ValidateMatrix := True;
  Err := '';
  for Y := 0 to IconSize - 1 do
  begin
    Row := Matrix[Y];
    if Length(Row) <> IconSize then
    begin
      Err := Format('Рядок %d має %d символів замість %d',
        [Y + 1, Length(Row), IconSize]);
      ValidateMatrix := False;
      Exit;
    end;
    for X := 1 to IconSize do
      if not (Row[X] in ['#', '.', ' ']) then
      begin
        Err := Format('Недопустимий символ у координаті x=%d, y=%d', [X - 1, Y]);
        ValidateMatrix := False;
        Exit;
      end;
  end;
end;

procedure ValidateMatrixOrFail(const Matrix: TIconMatrix);
var
  Err: string;
begin
  if not ValidateMatrix(Matrix, Err) then
    Fail(Err);
end;

procedure LoadMatrixFile(const FileName: string; var Matrix: TIconMatrix);
var
  Lines: TStringList;
  Y: LongInt;
  Row: string;
begin
  if not FileExists(FileName) then
    Fail('Не вдалося відкрити файл матриці: ' + FileName);
  Lines := TStringList.Create;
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
    Fail(Format('Матриця має %d рядків; потрібно рівно %d', [Lines.Count, IconSize]));
  for Y := 0 to IconSize - 1 do
  begin
    Row := Lines[Y];
    if Length(Row) <> IconSize then
      Fail(Format('Рядок %d має %d символів; потрібно %d',
        [Y + 1, Length(Row), IconSize]));
    Matrix[Y] := Row;
  end;
  Lines.Free;
  ValidateMatrixOrFail(Matrix);
end;

function MatrixText(const Matrix: TIconMatrix): string;
var
  Y: LongInt;
begin
  MatrixText := '';
  for Y := 0 to IconSize - 1 do
    MatrixText := MatrixText + Matrix[Y] + LineEnding;
end;


procedure SaveMatrixFile(const FileName: string; const Matrix: TIconMatrix);
var
  Lines: TStringList;
  Y: LongInt;
begin
  ValidateMatrixOrFail(Matrix);
  ForceDirectories(ExtractFileDir(FileName));
  Lines := TStringList.Create;
  for Y := 0 to IconSize - 1 do
    Lines.Add(Matrix[Y]);
  Lines.SaveToFile(FileName);
  Lines.Free;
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
  if not FileExists(FileName) then
    Fail('Не знайдено канонічну таблицю: ' + FileName);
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
        Fail('У канонічній таблиці забагато значків');
      IconLabel := Trim(Copy(LineText, OpenBrace + 1, CloseBrace - OpenBrace - 1));
      if not SameBytes(IconLabel, IconNames[IconIndex]) then
        Fail(Format('Несподівана назва значка %d: %s',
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
      Fail('Незакритий рядок у канонічній таблиці');
    RowText := Copy(LineText, Quote1 + 1, Quote2 - Quote1 - 1);
    if Length(RowText) <> IconSize then
      Fail(Format('Канонічний рядок %d значка %s має ширину %d',
        [RowIndex + 1, IconNames[IconIndex], Length(RowText)]));
    if RowIndex >= IconSize then
      Fail('У канонічному значку забагато рядків');

    if Mode = 0 then
      FlatIcons[IconIndex][RowIndex] := RowText
    else
      MixedIcons[IconIndex][RowIndex] := RowText;

    Inc(RowCounts[Mode, IconIndex]);
    Inc(RowIndex);
  end;
  Lines.Free;

  for Y := 0 to IconCount - 1 do
  begin
    if RowCounts[0, Y] <> IconSize then
      Fail(Format('Плоский значок %s: рядків %d замість %d',
        [IconNames[Y], RowCounts[0, Y], IconSize]));
    if RowCounts[1, Y] <> IconSize then
      Fail(Format('Змішаний значок %s: рядків %d замість %d',
        [IconNames[Y], RowCounts[1, Y], IconSize]));
  end;
end;

function BuildEditorJson: string;
var
  I, Y: LongInt;
  Differs: Boolean;
begin
  BuildEditorJson := '[';
  for I := 0 to IconCount - 1 do
  begin
    if I > 0 then
      BuildEditorJson := BuildEditorJson + ',';
    Differs := False;
    for Y := 0 to IconSize - 1 do
      if FlatIcons[I][Y] <> MixedIcons[I][Y] then
        Differs := True;

    BuildEditorJson := BuildEditorJson + '{"name":' + JsonQuote(IconNames[I]) + ',"flat":[';
    for Y := 0 to IconSize - 1 do
    begin
      if Y > 0 then
        BuildEditorJson := BuildEditorJson + ',';
      BuildEditorJson := BuildEditorJson + JsonQuote(FlatIcons[I][Y]);
    end;
    BuildEditorJson := BuildEditorJson + '],"mixed":[';
    for Y := 0 to IconSize - 1 do
    begin
      if Y > 0 then
        BuildEditorJson := BuildEditorJson + ',';
      BuildEditorJson := BuildEditorJson + JsonQuote(MixedIcons[I][Y]);
    end;
    if Differs then
      BuildEditorJson := BuildEditorJson + '],"mixed_differs":true}'
    else
      BuildEditorJson := BuildEditorJson + '],"mixed_differs":false}';
  end;
  BuildEditorJson := BuildEditorJson + ']';
end;

procedure WriteEditorHtml(const OutputFile, TemplateFile: string);
var
  Lines: TStringList;
  HtmlText, JsonText: string;
  Position: SizeInt;
begin
  if not FileExists(TemplateFile) then
    Fail('Не знайдено HTML-шаблон: ' + TemplateFile);
  Lines := TStringList.Create;
  Lines.LoadFromFile(TemplateFile);
  HtmlText := Lines.Text;
  Lines.Free;
  Position := Pos('__ICON_DATA__', HtmlText);
  if Position = 0 then
    Fail('У HTML-шаблоні немає маркера __ICON_DATA__');
  JsonText := BuildEditorJson;
  Delete(HtmlText, Position, Length('__ICON_DATA__'));
  Insert(JsonText, HtmlText, Position);

  if ExtractFileDir(OutputFile) <> '' then
    ForceDirectories(ExtractFileDir(OutputFile));
  Lines := TStringList.Create;
  Lines.Text := HtmlText;
  Lines.SaveToFile(OutputFile);
  Lines.Free;
end;

function BuildCsv: string;
var
  I, X, Y: LongInt;
  Changed: LongInt;
begin
  BuildCsv := 'icon_index,icon,x,y,flat,mixed,changed' + LineEnding;
  for I := 0 to IconCount - 1 do
    for Y := 0 to IconSize - 1 do
      for X := 0 to IconSize - 1 do
      begin
        if FlatIcons[I][Y][X + 1] <> MixedIcons[I][Y][X + 1] then
          Changed := 1
        else
          Changed := 0;
        BuildCsv := BuildCsv + IntToStr(I) + ',' + CsvQuote(IconNames[I]) + ',' +
          IntToStr(X) + ',' + IntToStr(Y) + ',' +
          PixelLabel(FlatIcons[I][Y][X + 1]) + ',' +
          PixelLabel(MixedIcons[I][Y][X + 1]) + ',' +
          IntToStr(Changed) + LineEnding;
      end;
end;

function WriteTextFile(const FileName, Content: string; var Err: string): Boolean;
var
  Stream: TFileStream;
  TempName, BackupName: string;
  HadOriginal: Boolean;
begin
  WriteTextFile := False;
  Err := '';
  if ExtractFileDir(FileName) <> '' then
    ForceDirectories(ExtractFileDir(FileName));
  TempName := FileName + '.tmp';
  BackupName := FileName + '.bak';
  if FileExists(TempName) then
    DeleteFile(TempName);
  if FileExists(BackupName) then
    DeleteFile(BackupName);

  Stream := TFileStream.Create(TempName, fmCreate);
  if Length(Content) > 0 then
    Stream.WriteBuffer(Content[1], Length(Content));
  Stream.Free;

  HadOriginal := FileExists(FileName);
  if HadOriginal and (not RenameFile(FileName, BackupName)) then
  begin
    DeleteFile(TempName);
    Err := 'Не вдалося зберегти попередню версію: ' + FileName;
    Exit;
  end;

  if not RenameFile(TempName, FileName) then
  begin
    if HadOriginal then
      RenameFile(BackupName, FileName);
    DeleteFile(TempName);
    Err := 'Не вдалося записати файл: ' + FileName;
    Exit;
  end;

  if HadOriginal then
    DeleteFile(BackupName);
  WriteTextFile := True;
end;

procedure WriteTextFileOrFail(const FileName, Content: string);
var
  Err: string;
begin
  if not WriteTextFile(FileName, Content, Err) then
    Fail(Err);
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
  repeat
    if (Search.Attr and faDirectory) = 0 then
    begin
      Stem := ChangeFileExt(Search.Name, '');
      Dash := LastDelimiter('-', Stem);
      if Dash = 0 then
        Fail('Невідомий файл матриці: ' + Search.Name);
      Key := Copy(Stem, 1, Dash - 1);
      Style := Copy(Stem, Dash + 1, MaxInt);
      IconIndex := IconIndexFromKey(Key);
      StyleIndex := MatrixStyleIndex(Style);
      if IconIndex < 0 then
        Fail('Невідомий ключ значка у файлі: ' + Search.Name);
      if OverrideFlags[StyleIndex, IconIndex] then
        Fail('Дубль матриці значка: ' + Search.Name);
      FileName := IncludeTrailingPathDelimiter(Directory) + Search.Name;
      LoadMatrixFile(FileName, Matrix);
      OverrideMatrices[StyleIndex, IconIndex] := Matrix;
      OverrideFlags[StyleIndex, IconIndex] := True;
    end;
  until FindNext(Search) <> 0;
  FindClose(Search);
end;

function BuildPascalOverrideInclude: string;
var
  Lines: TStringList;
  I, Y: LongInt;
begin
  Lines := TStringList.Create;
  Lines.Add('{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }');
  Lines.Add('{ Створено ui/tools/icon_workbench.pas; не редагувати вручну. }');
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
  BuildPascalOverrideInclude := Lines.Text;
  Lines.Free;
end;

function OverrideFileName(const Directory, Key, Style: string): string;
begin
  OverrideFileName := IncludeTrailingPathDelimiter(Directory) + Key + '-' + Style + '.txt';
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
  Target, PreviousText, IncludeText, Err, WriteErr: string;
  HadPrevious: Boolean;
  Lines: TStringList;
begin
  IconIndex := IconIndexFromKey(Key);
  if IconIndex < 0 then
    Fail('Невідомий ключ значка: ' + Key);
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
    Lines.LoadFromFile(Target);
    PreviousText := Lines.Text;
    Lines.Free;
  end;

  ForceDirectories(Directory);
  WriteTextFileOrFail(Target, MatrixText(Matrix));

  if GenerateInclude then
  begin
    if not WriteTextFile(DefaultOverrideInclude, IncludeText, Err) then
    begin
      WriteErr := Err;
      if HadPrevious then
        WriteTextFile(Target, PreviousText, Err)
      else
        DeleteFile(Target);
      Fail(WriteErr);
    end;
  end;
end;

procedure ResetOverride(const Key, Style, Directory: string;
  GenerateInclude: Boolean);
var
  IconIndex, StyleIndex, RowIndex: LongInt;
  Target, PreviousText, IncludeText, Err, WriteErr: string;
  HadPrevious: Boolean;
  Lines: TStringList;
begin
  IconIndex := IconIndexFromKey(Key);
  if IconIndex < 0 then
    Fail('Невідомий ключ значка: ' + Key);
  StyleIndex := MatrixStyleIndex(Style);
  LoadExistingOverrides(Directory);
  Target := OverrideFileName(Directory, Key, Style);
  HadPrevious := FileExists(Target);
  PreviousText := '';
  if HadPrevious then
  begin
    Lines := TStringList.Create;
    Lines.LoadFromFile(Target);
    PreviousText := Lines.Text;
    Lines.Free;
  end;

  OverrideFlags[StyleIndex, IconIndex] := False;
  for RowIndex := 0 to IconSize - 1 do
    OverrideMatrices[StyleIndex, IconIndex][RowIndex] :=
      StringOfChar(' ', IconSize);
  if GenerateInclude then
    IncludeText := BuildPascalOverrideInclude;

  if HadPrevious and (not DeleteFile(Target)) then
    Fail('Не вдалося видалити override: ' + Target);

  if GenerateInclude then
  begin
    if not WriteTextFile(DefaultOverrideInclude, IncludeText, Err) then
    begin
      WriteErr := Err;
      if HadPrevious then
        WriteTextFile(Target, PreviousText, Err);
      Fail(WriteErr);
    end;
  end;
end;

{
  Порівняння тексту без залежності від кодової сторінки: літерали цього файлу несуть
  CP21866 (KOI8-U), а рядки, зібрані в рантаймі (Format, TStringList), мають системну
  сторінку UTF-8. Порівнюємо в Unicode, щоб не залежати від збігу сторінок.
}
function TextHas(const Sub, Text: string): Boolean;
begin
  TextHas := Pos(UnicodeString(Sub), UnicodeString(Text)) > 0;
end;

procedure SelfTest;
var
  Matrix: TIconMatrix;
  Y: LongInt;
  JsonText, CsvText, PascalText, Err: string;
begin
  InitMatrices;
  LoadCanonicalInclude(DefaultInclude);
  for Y := 0 to IconSize - 1 do
    Matrix[Y] := StringOfChar('#', IconSize);
  ValidateMatrixOrFail(Matrix);
  Matrix[0] := StringOfChar('.', IconSize);
  ValidateMatrixOrFail(Matrix);
  Matrix[0] := StringOfChar('@', IconSize);
  if ValidateMatrix(Matrix, Err) then
    Fail('Самотест прийняв невідомий символ');
  if not TextHas('Недопустимий символ', Err) then
    Fail('Самотест відхилив матрицю з іншої причини: ' + Err);
  Matrix[0] := StringOfChar('#', IconSize);

  JsonText := BuildEditorJson;
  if not TextHas('"name":' + JsonQuote(IconNames[0]), JsonText) then
    Fail('JSON редактора не містить першого значка');
  if Pos('"mixed_differs":', JsonText) = 0 then
    Fail('JSON редактора не містить різницю стилів');

  CsvText := BuildCsv;
  if Pos('icon_index,icon,x,y,flat,mixed,changed', CsvText) <> 1 then
    Fail('CSV має неправильний заголовок');
  if not TextHas('0,"Командер",0,0,', CsvText) then
    Fail('CSV не містить початкову координату першого значка');
  if not TextHas('6,"Вишня",31,31,', CsvText) then
    Fail('CSV не містить останню координату останнього значка');

  FillChar(OverrideFlags, SizeOf(OverrideFlags), 0);
  OverrideFlags[1, 0] := True;
  OverrideMatrices[1, 0] := Matrix;
  PascalText := BuildPascalOverrideInclude;
  if Pos('IconUserMixedEnabled[0] := True;', PascalText) = 0 then
    Fail('Pascal include не містить прапор змішаного override');

  WriteLn('icon_workbench selftest: OK');
end;

procedure PrintUsage;
begin
  WriteLn('Майстерня значків WSM (FPC)');
  WriteLn('  --editor-html [PATH]                    створити офлайн-редактор HTML');
  WriteLn('  --pixels-csv PATH                       експортувати координати пікселів');
  WriteLn('  --apply-matrix FILE --icon KEY --style flat|mixed [--generate] [--dry-run]');
  WriteLn('  --reset-override --icon KEY --style flat|mixed [--generate] [--dry-run]');
  WriteLn('  --override-dir DIR                      каталог sidecar-матриць');
  WriteLn('  --selftest                              самоперевірка без запису');
  WriteLn('Ключі: commander settings taskmgr seed dashboard installer cherry');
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
        Fail('--pixels-csv потребує шлях');
      Inc(I);
      OutputFile := ParamStr(I);
    end
    else if ParamStr(I) = '--apply-matrix' then
    begin
      Action := 'apply';
      if I = ParamCount then
        Fail('--apply-matrix потребує шлях');
      Inc(I);
      InputFile := ParamStr(I);
    end
    else if ParamStr(I) = '--reset-override' then
      Action := 'reset'
    else if ParamStr(I) = '--icon' then
    begin
      if I = ParamCount then
        Fail('--icon потребує ключ');
      Inc(I);
      IconKey := ParamStr(I);
    end
    else if ParamStr(I) = '--style' then
    begin
      if I = ParamCount then
        Fail('--style потребує flat або mixed');
      Inc(I);
      Style := ParamStr(I);
    end
    else if ParamStr(I) = '--override-dir' then
    begin
      if I = ParamCount then
        Fail('--override-dir потребує шлях');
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
      Fail('Невідомий аргумент: ' + ParamStr(I));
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
      Fail('--editor-html не поєднується з параметрами матриці');
    ApplyLoadedOverridesToCanonical(OverrideDir);
    WriteEditorHtml(OutputFile, DefaultTemplate);
    WriteLn('Редактор створено: ', OutputFile);
  end
  else if Action = 'csv' then
  begin
    if DryRun or GenerateInclude or (IconKey <> '') or (Style <> '') then
      Fail('--pixels-csv не поєднується з параметрами матриці');
    ApplyLoadedOverridesToCanonical(OverrideDir);
    WriteTextFileOrFail(OutputFile, BuildCsv);
    WriteLn('CSV створено: ', OutputFile);
  end
  else if Action = 'apply' then
  begin
    if (IconKey = '') or (Style = '') then
      Fail('--apply-matrix потребує --icon і --style');
    if IconIndexFromKey(IconKey) < 0 then
      Fail('Невідомий ключ значка: ' + IconKey);
    if DryRun then
    begin
      LoadMatrixFile(InputFile, Matrix);
      LoadExistingOverrides(OverrideDir);
      IconIndex := IconIndexFromKey(IconKey);
      StyleIndex := MatrixStyleIndex(Style);
      OverrideFlags[StyleIndex, IconIndex] := True;
      OverrideMatrices[StyleIndex, IconIndex] := Matrix;
      BuildPascalOverrideInclude;
      WriteLn('Матриця коректна; жоден файл не змінено.');
    end
    else
    begin
      ApplyOverride(InputFile, IconKey, Style, OverrideDir, GenerateInclude);
      WriteLn('Матрицю застосовано: ', OverrideFileName(OverrideDir, IconKey, Style));
    end;
  end
  else if Action = 'reset' then
  begin
    if (IconKey = '') or (Style = '') then
      Fail('--reset-override потребує --icon і --style');
    if IconIndexFromKey(IconKey) < 0 then
      Fail('Невідомий ключ значка: ' + IconKey);
    if DryRun then
    begin
      LoadExistingOverrides(OverrideDir);
      IconIndex := IconIndexFromKey(IconKey);
      StyleIndex := MatrixStyleIndex(Style);
      OverrideFlags[StyleIndex, IconIndex] := False;
      BuildPascalOverrideInclude;
      WriteLn('Override буде скинуто; жоден файл не змінено.');
    end
    else
    begin
      ResetOverride(IconKey, Style, OverrideDir, GenerateInclude);
      WriteLn('Override скинуто: ', OverrideFileName(OverrideDir, IconKey, Style));
    end;
  end;

  if GenerateInclude and ((Action = 'apply') or (Action = 'reset')) then
    WriteLn('Pascal include оновлено: ', DefaultOverrideInclude);
end;

begin
  Run;
end.
