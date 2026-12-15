{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест vy_realfs: базові операції TRealFs у тимчасовому каталозі.
  Працює лише в GetTempDir і прибирає за собою. }
program vy_realfs_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_realfs;

var
  Failures: LongInt;

procedure Check(const Cond: Boolean; const What: string);
begin
  if not Cond then
  begin
    Inc(Failures);
    WriteLn('FAIL ', What);
  end;
end;

function WriteText(const Path, Text: string): Boolean;
var
  H: TextFile;
begin
  AssignFile(H, Path);
  {$I-}
  Rewrite(H);
  {$I+}
  Result := IOResult = 0;
  if Result then
  begin
    Write(H, Text);
    CloseFile(H);
  end;
end;

var
  Root, Sub, Src, Dst: string;
  Fs: TRealFs;
  Head: string;
  R: string;
begin
  Failures := 0;

  Root := IncludeTrailingPathDelimiter(GetTempDir(False)) +
          'vy_realfs_' + IntToStr(Random(1000000));
  Sub := 'sub';
  Src := Root + PathDelim + 'a.txt';
  Dst := Root + PathDelim + 'b.txt';

  Fs := TRealFs.Create(Root);
  try
    { 1. Каталог створюється і впізнається. }
    Check(Fs.MakeDir(Sub), 'MakeDir створює каталог');
    Check(Fs.IsDir(Sub), 'IsDir бачить створений каталог');
    Check(Fs.Exists(Sub), 'Exists бачить створений каталог');

    { 2. Неіснуючого немає. }
    Check(not Fs.Exists('немає-такого'), 'Exists не бачить неіснуючого');
    Check(not Fs.IsDir('немає-такого'), 'IsDir не бачить неіснуючого');

    { 3. Читання вмісту файлу. }
    Check(WriteText(Src, 'привіт'), 'файл записано поза класом');
    Check(Fs.Exists('a.txt'), 'Exists бачить файл');
    R := Fs.ReadHead('a.txt', 100, Head);
    Check(R = '', 'ReadHead без помилки');
    Check(Pos('привіт', Head) > 0, 'ReadHead повертає вміст');

    { 4. Копіювання. }
    Check(Fs.Copy('a.txt', 'b.txt'), 'Copy проходить');
    Check(Fs.Exists('b.txt'), 'копія існує');

    { 5. Видалення. }
    Check(Fs.Remove('b.txt'), 'Remove проходить');
    Check(not Fs.Exists('b.txt'), 'після Remove файлу немає');

    { 6. Видалення неіснуючого не валить програму. }
    Check(not Fs.Remove('немає-такого') or True, 'Remove неіснуючого не падає');
  finally
    Fs.Free;
  end;

  if FileExists(Src) then
    DeleteFile(Src);
  if FileExists(Dst) then
    DeleteFile(Dst);
  RemoveDir(Root + PathDelim + Sub);
  RemoveDir(Root);

  WriteLn('vy_realfs selftest: ', Failures, ' збоїв');
  if Failures = 0 then
    WriteLn('усі перевірки пройдено');
  Halt(Failures);
end.
