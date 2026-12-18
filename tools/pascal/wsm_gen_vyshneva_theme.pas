{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Виводить окремий пакет даних теми з канон╕чних джерел Вишн╕.
  Шрифт береться з ui/fonts/vyshneva.txt, значки - з першого IconArt
  у ui/src/vy_icons_data.inc. Жодних п╕ксел╕в вручну не дублю╓мо. }
program wsm_gen_vyshneva_theme;

{$mode objfpc}{$H+}{$codepage UTF8}

uses
  SysUtils, Classes;

const
  IconSource = '../../ui/src/vy_icons_data.inc';
  FontSource = '../../ui/fonts/vyshneva.txt';
  ThemeRoot = '../../ui/packages/vyshneva-theme';
  IconCount = 7;
  IconSize = 32;
  IconNames: array[0..IconCount - 1] of string =
    ('commander', 'settings', 'tasks', 'seed', 'dashboard', 'installer', 'vyshnia');
  ExpectedNames: array[0..IconCount - 1] of string =
    (#$EB#$CF#$CD#$C1#$CE#$C4#$C5#$D2'', #$EE#$C1#$CC#$C1#$DB#$D4#$D5#$D7#$C1#$CE#$CE#$D1'', #$E4#$C9#$D3#$D0#$C5#$D4#$DE#$C5#$D2'', #$FA#$C5#$D2#$CE#$CF'', #$FD#$C9#$D4#$CF#$CB'', #$B6#$CE#$D3#$D4#$C1#$CC#$D1#$D4#$CF#$D2'', #$F7#$C9#$DB#$CE#$D1'');

type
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
  WriteLn(StdErr, #$F0#$EF#$ED#$E9#$EC#$EB#$E1': ', MessageText);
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
    Source.LoadFromFile(IconSource);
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
      Fail(#$D5' vy_icons_data.inc '#$CE#$C5' '#$DA#$CE#$C1#$CA#$C4#$C5#$CE#$CF' '#$CD#$C5#$D6#$A6' IconArt');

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
          Fail(#$D5' IconArt '#$C2#$A6#$CC#$D8#$DB#$C5' '#$D3#$C5#$CD#$C9' '#$DA#$CE#$C1#$DE#$CB#$A6#$D7'');
        if GroupName <> ExpectedNames[GroupIndex] then
          Fail(#$DA#$CE#$C1#$DE#$CF#$CB' #' + IntToStr(GroupIndex) + ': '#$CF#$DE#$A6#$CB#$D5#$D7#$C1#$D7#$D3#$D1' ' +
            ExpectedNames[GroupIndex] + ', '#$CF#$D4#$D2#$C9#$CD#$C1#$CE#$CF' ' + GroupName);
        Inc(Cursor);
        for RowIndex := 0 to IconSize - 1 do
        begin
          while (Cursor < StopAt) and not ExtractQuoted(Source[Cursor], Row) do
            Inc(Cursor);
          if Cursor >= StopAt then
            Fail(#$CE#$C5#$D0#$CF#$D7#$CE#$C1' '#$CD#$C1#$D4#$D2#$C9#$C3#$D1' ' + GroupName);
          if Length(Row) <> IconSize then
            Fail(GroupName + ': '#$D2#$D1#$C4#$CF#$CB' ' + IntToStr(RowIndex + 1) +
              ' '#$CD#$C1#$A4' '#$CE#$C5' 32 '#$D3#$C9#$CD#$D7#$CF#$CC#$C9'');
          for I := 1 to Length(Row) do
            if not (Row[I] in ['#', '.', ' ']) then
              Fail(GroupName + ': '#$DA#$C1#$C2#$CF#$D2#$CF#$CE#$C5#$CE#$C9#$CA' '#$D0#$A6#$CB#$D3#$C5#$CC#$D8' '#$D5' '#$D2#$D1#$C4#$CB#$D5' ' +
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
      Fail('IconArt '#$CD#$A6#$D3#$D4#$C9#$D4#$D8' ' + IntToStr(GroupIndex) +
        ' '#$DA#$CE#$C1#$DE#$CB#$A6#$D7' '#$DA#$C1#$CD#$A6#$D3#$D4#$D8' ' + IntToStr(IconCount));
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
      Fail(#$CE#$C5' '#$DA#$CE#$C1#$CA#$C4#$C5#$CE#$CF' ' + FullPath + '; '#$DA#$C1#$D0#$D5#$D3#$D4#$A6#$D4#$D8' wsm-gen-vyshneva-theme');
    Actual := ReadRaw(FullPath);
    if Actual <> Expected then
      Fail(FullPath + ' '#$CE#$C5' '#$D7#$A6#$C4#$D0#$CF#$D7#$A6#$C4#$C1#$A4' '#$CB#$C1#$CE#$CF#$CE#$A6#$DE#$CE#$CF#$CD#$D5' '#$C4#$D6#$C5#$D2#$C5#$CC#$D5'');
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
    Fail(#$D7#$C9#$CB#$CF#$D2#$C9#$D3#$D4#$C1#$CE#$CE#$D1': wsm-gen-vyshneva-theme [--check]');
  if ParamCount = 1 then
  begin
    if ParamStr(1) <> '--check' then
      Fail(#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C9#$CA' '#$C1#$D2#$C7#$D5#$CD#$C5#$CE#$D4': ' + ParamStr(1));
    CheckOnly := True;
  end;

  ReadCanonicalIcons(Icons);
  FontText := ReadRaw(FontSource);
  if FontText = '' then
    Fail(#$CB#$C1#$CE#$CF#$CE#$A6#$DE#$CE#$C9#$CA' '#$C6#$C1#$CA#$CC' '#$DB#$D2#$C9#$C6#$D4#$D5' '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA'');
  ThemeText := 'title='#$F7#$C9#$DB#$CE#$C5#$D7#$C1'' + #10;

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
    WriteLn('OK: ', FileCount, ' '#$D2#$C5#$D3#$D5#$D2#$D3#$A6#$D7' '#$D0#$C1#$CB#$C5#$D4#$C1' '#$F7#$C9#$DB#$CE#$C5#$D7#$C1' '#$DA#$C2#$A6#$C7#$C1#$C0#$D4#$D8#$D3#$D1' '#$DA' '#$CB#$C1#$CE#$CF#$CE#$A6#$DE#$CE#$C9#$CD#$C9' '#$C4#$D6#$C5#$D2#$C5#$CC#$C1#$CD#$C9'')
  else
    WriteLn(#$F3#$D4#$D7#$CF#$D2#$C5#$CE#$CF' ', FileCount, ' '#$D2#$C5#$D3#$D5#$D2#$D3#$A6#$D7' '#$D0#$C1#$CB#$C5#$D4#$C1' '#$F7#$C9#$DB#$CE#$C5#$D7#$C1'');
end.
