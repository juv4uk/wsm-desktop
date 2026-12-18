{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Виводить окремий пакет даних теми з канонічних джерел Вишні.
  Шрифт береться з ui/fonts/vyshneva.txt, значки — з першого IconArt
  у ui/src/vy_icons_data.inc. Жодних пікселів вручну не дублюємо. }
program wsm_gen_vyshneva_theme;

{$mode objfpc}{$H+}{$codepage UTF8}

uses
  SysUtils, Classes, fpwidestring, cpkoi8_u;

const
  IconSource = '../../ui/src/vy_icons_data.inc';
  FontSource = '../../ui/fonts/vyshneva.txt';
  ThemeRoot = '../../ui/packages/vyshneva-theme';
  IconCount = 7;
  IconSize = 32;
  IconNames: array[0..IconCount - 1] of string =
    ('commander', 'settings', 'tasks', 'seed', 'dashboard', 'installer', 'vyshnia');
  ExpectedNames: array[0..IconCount - 1] of string =
    ('Командер', 'Налаштування', 'Диспетчер', 'Зерно', 'Щиток', 'Інсталятор', 'Вишня');

type
  TKoi8UString = type AnsiString(21866);

  TIconRows = array[0..IconSize - 1] of string;
  TIconSet = array[0..IconCount - 1] of TIconRows;

function ReadRaw(const Path: string): string;
var
  Stream: TFileStream;
begin
  Stream := TFileStream.Create(Path, fmOpenRead or fmShareDenyWrite);
  try
    SetLength(Result, Stream.Size);
    if Stream.Size > 0 then
      Stream.ReadBuffer(Result[1], Stream.Size);
  finally
    Stream.Free;
  end;
end;

{ The icon source is physical KOI8-U (CP21866). Decode only at this parser
  boundary; expected names and TStringList comparisons remain UTF-8. }
function ReadKOI8USourceAsUTF8(const Path: string): string;
var
  RawData, RoundTrip: TKoi8UString;
  UnicodeData: UnicodeString;
  I: SizeInt;
begin
  RawData := TKoi8UString(ReadRaw(Path));
  if StringCodePage(RawData) <> 21866 then
    raise Exception.Create('KOI8-U source lost CP21866 tag: ' + Path);

  SetMultiByteConversionCodePage(21866);
  SetMultiByteConversionCodePage(21866);
  UnicodeData := UnicodeString(RawData);
  RoundTrip := TKoi8UString(UnicodeData);
  if (StringCodePage(RoundTrip) <> 21866) or
     (Length(RoundTrip) <> Length(RawData)) then
    raise Exception.Create('KOI8-U source round-trip failed: ' + Path);
  for I := 1 to Length(RawData) do
    if RawData[I] <> RoundTrip[I] then
      raise Exception.Create('KOI8-U source byte changed at ' +
        IntToStr(I) + ': ' + Path);

  Result := UTF8Encode(UnicodeData);
end;

procedure WriteRaw(const Path, Data: string);
var
  Stream: TFileStream;
begin
  ForceDirectories(ExtractFileDir(Path));
  Stream := TFileStream.Create(Path, fmCreate);
  try
    if Data <> '' then
      Stream.WriteBuffer(Data[1], Length(Data));
  finally
    Stream.Free;
  end;
end;

function ExtractQuoted(const Line: string; out Value: string): Boolean;
var
  FirstQuote, LastQuote: LongInt;
begin
  FirstQuote := Pos(#39, Line);
  LastQuote := LastDelimiter(#39, Line);
  Result := (FirstQuote > 0) and (LastQuote > FirstQuote);
  if Result then
    Value := Copy(Line, FirstQuote + 1, LastQuote - FirstQuote - 1)
  else
    Value := '';
end;

procedure Fail(const MessageText: string);
begin
  WriteLn(StdErr, 'ПОМИЛКА: ', MessageText);
  Halt(1);
end;

procedure ReadCanonicalIcons(out Icons: TIconSet);
var
  Source: TStringList;
  StartAt, StopAt, Cursor, I, GroupIndex, RowIndex: LongInt;
  OpenBrace, CloseBrace: LongInt;
  GroupName, Row: string;
begin
  Source := TStringList.Create;
  try
    Source.Text := ReadKOI8USourceAsUTF8(IconSource);
    StartAt := -1;
    StopAt := -1;
    for I := 0 to Source.Count - 1 do
    begin
      if Pos('IconArt: array', Source[I]) > 0 then
        StartAt := I
      else if (StartAt >= 0) and (Pos('IconArtDither: array', Source[I]) > 0) then
      begin
        StopAt := I;
        Break;
      end;
    end;
    if (StartAt < 0) or (StopAt <= StartAt) then
      Fail('у vy_icons_data.inc не знайдено межі IconArt');

    Cursor := StartAt + 1;
    GroupIndex := 0;
    while Cursor < StopAt do
    begin
      OpenBrace := Pos('{', Source[Cursor]);
      CloseBrace := Pos('}', Source[Cursor]);
      if (OpenBrace > 0) and (CloseBrace > OpenBrace) then
      begin
        GroupName := Trim(Copy(Source[Cursor], OpenBrace + 1,
          CloseBrace - OpenBrace - 1));
        if GroupIndex >= IconCount then
          Fail('у IconArt більше семи значків');
        if GroupName <> ExpectedNames[GroupIndex] then
          Fail('значок #' + IntToStr(GroupIndex) + ': очікувався ' +
            ExpectedNames[GroupIndex] + ', отримано ' + GroupName);
        Inc(Cursor);
        for RowIndex := 0 to IconSize - 1 do
        begin
          while (Cursor < StopAt) and not ExtractQuoted(Source[Cursor], Row) do
            Inc(Cursor);
          if Cursor >= StopAt then
            Fail('неповна матриця ' + GroupName);
          if Length(Row) <> IconSize then
            Fail(GroupName + ': рядок ' + IntToStr(RowIndex + 1) +
              ' має не 32 символи');
          for I := 1 to Length(Row) do
            if not (Row[I] in ['#', '.', ' ']) then
              Fail(GroupName + ': заборонений піксель у рядку ' +
                IntToStr(RowIndex + 1));
          Icons[GroupIndex][RowIndex] := Row;
          Inc(Cursor);
        end;
        Inc(GroupIndex);
      end
      else
        Inc(Cursor);
    end;
    if GroupIndex <> IconCount then
      Fail('IconArt містить ' + IntToStr(GroupIndex) +
        ' значків замість ' + IntToStr(IconCount));
  finally
    Source.Free;
  end;
end;

procedure EmitFile(const RelativePath, Expected: string; CheckOnly: Boolean;
  var FileCount: LongInt);
var
  FullPath, Actual: string;
begin
  FullPath := ThemeRoot + PathDelim + RelativePath;
  if CheckOnly then
  begin
    if not FileExists(FullPath) then
      Fail('не знайдено ' + FullPath + '; запустіть wsm-gen-vyshneva-theme');
    Actual := ReadRaw(FullPath);
    if Actual <> Expected then
      Fail(FullPath + ' не відповідає канонічному джерелу');
  end
  else
    WriteRaw(FullPath, Expected);
  Inc(FileCount);
end;

var
  Icons: TIconSet;
  FontText, ThemeText, IconText, RowText: string;
  CheckOnly: Boolean;
  FileCount, I, R: LongInt;
begin
  CheckOnly := False;
  if ParamCount > 1 then
    Fail('використання: wsm-gen-vyshneva-theme [--check]');
  if ParamCount = 1 then
  begin
    if ParamStr(1) <> '--check' then
      Fail('невідомий аргумент: ' + ParamStr(1));
    CheckOnly := True;
  end;

  ReadCanonicalIcons(Icons);
  FontText := ReadRaw(FontSource);
  if FontText = '' then
    Fail('канонічний файл шрифту порожній');
  ThemeText := 'title=Вишнева' + #10;

  FileCount := 0;
  EmitFile('theme.conf', ThemeText, CheckOnly, FileCount);
  EmitFile('font.txt', FontText, CheckOnly, FileCount);

  for I := 0 to IconCount - 1 do
  begin
    RowText := '';
    for R := 0 to IconSize - 1 do
      RowText := RowText + Icons[I][R] + #10;
    EmitFile('icons' + PathDelim + IconNames[I] + '.txt',
      RowText, CheckOnly, FileCount);
  end;

  IconText := '';
  for R := 0 to IconSize - 1 do
  begin
    RowText := Icons[6][R];
    for I := 1 to Length(RowText) do
      if RowText[I] = ' ' then
        RowText[I] := '.';
    IconText := IconText + RowText + #10;
  end;
  EmitFile('icon.txt', IconText, CheckOnly, FileCount);

  if CheckOnly then
    WriteLn('OK: ', FileCount, ' ресурсів пакета Вишнева збігаються з канонічними джерелами')
  else
    WriteLn('Створено ', FileCount, ' ресурсів пакета Вишнева');
end.
