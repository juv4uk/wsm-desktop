{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  Локальна збірка пакета Кісточкою: власний компілятор FPC-підмножини
  (tools/pascal/kistochka) замість FPC. Виходить один виконуваний файл:
  ELF для Linux або PE32+ для UEFI; пакування, кеш і сховище лишаються
  в bazar_build.

  Кісточка знає лише `-o ВИХІД [-Tlinux|-Tuefi] [-Fu ТЕКА]... [-dСИМВОЛ]
  [--diag] ФАЙЛ.pas`, тож профілю FPC (-Cp/-Op/-Cf) у неї немає: збірка
  завжди базова x86-64 (v1).
}
{$mode fpc}{$H+}{$CODEPAGE UTF8}
unit bazar_kistochka_build;

interface

{ Шлях компілятора вказує на Кісточку: ім'я файла починається з kistochka. }
function IsKistochkaCompiler(const CompilerPath: string): Boolean;

{ `kistochka -o ВИХІД -Tlinux -Fu ДЖЕРЕЛА ПРОЄКТ.pas` у теці джерел.
  Виходом має бути звичайний файл ВИХІД у OutputDir. }
function CompileKistochkaProject(const CompilerPath, SourceDir, ProjectFile,
  OutputDir, OutputName: string; var CompilerLog, ErrorText: string): Boolean;
function CompileKistochkaProjectWithDefines(const CompilerPath, SourceDir,
  ProjectFile, OutputDir, OutputName, DefinesCsv: string;
  var CompilerLog, ErrorText: string): Boolean;
function CompileKistochkaProjectWithDefinesForTarget(const CompilerPath,
  SourceDir, ProjectFile, OutputDir, OutputName, DefinesCsv, CodeTarget: string;
  var CompilerLog, ErrorText: string): Boolean;

implementation

uses
  SysUtils, bazar_nar, bazar_cpu_build;

function IsKistochkaCompiler(const CompilerPath: string): Boolean;
var
  Name: string;
begin
  Name := LowerCase(ExtractFileName(CompilerPath));
  IsKistochkaCompiler := (Length(Name) >= 9) and (Copy(Name, 1, 9) = 'kistochka');
end;

{ Одне ім'я файла в корені пакета: без шляху й без .. }
function SafeName(const S: string): Boolean;
begin
  SafeName := (S <> '') and (Pos('/', S) = 0) and (Pos('\', S) = 0) and
    (S <> '.') and (S <> '..');
end;

function CompileKistochkaProjectWithDefinesForTarget(const CompilerPath,
  SourceDir, ProjectFile, OutputDir, OutputName, DefinesCsv, CodeTarget: string;
  var CompilerLog, ErrorText: string): Boolean;
var
  SourcePath, FullSourceDir, FullOutputDir, BuiltFile, Ext: string;
  Parameters: array of string;
  ExitCode, I, DefineCount: LongInt;
begin
  CompileKistochkaProjectWithDefinesForTarget := False;
  CompilerLog := '';
  ErrorText := '';
  if (CodeTarget <> 'linux') and (CodeTarget <> 'uefi') then
  begin
    ErrorText := 'ціль Кісточки має бути linux або uefi';
    Exit;
  end;
  if not BuildDefinesValid(DefinesCsv) then
  begin
    ErrorText := 'недопустимий список Pascal compile defines';
    Exit;
  end;
  if not SafeName(ProjectFile) then
  begin
    ErrorText := 'проєкт має бути файлом у корені пакета, без шляху';
    Exit;
  end;
  if not SafeName(OutputName) then
  begin
    ErrorText := 'ім''я вихідної програми має бути одним ім''ям файла';
    Exit;
  end;
  Ext := LowerCase(ExtractFileExt(ProjectFile));
  if (Ext <> '.pas') and (Ext <> '.pp') and (Ext <> '.lpr') then
  begin
    ErrorText := 'проєкт має бути .pas, .pp або .lpr';
    Exit;
  end;
  FullSourceDir := ExpandFileName(SourceDir);
  SourcePath := IncludeTrailingPathDelimiter(FullSourceDir) + ProjectFile;
  if IsLink(FullSourceDir) or not DirectoryExists(FullSourceDir) then
  begin
    ErrorText := 'каталог джерел не знайдено або це символьне посилання';
    Exit;
  end;
  if IsLink(SourcePath) or not IsRegularFile(SourcePath) then
  begin
    ErrorText := 'файл проєкту не знайдено або це не звичайний файл: ' +
      ProjectFile;
    Exit;
  end;
  FullOutputDir := ExpandFileName(OutputDir);
  if (FullOutputDir = '') or (FullOutputDir = FullSourceDir) then
  begin
    ErrorText := 'потрібна окрема тека для результату';
    Exit;
  end;
  if IsLink(FullOutputDir) then
  begin
    ErrorText := 'тека результату не може бути символьним посиланням';
    Exit;
  end;
  if not ForceDirectories(FullOutputDir) then
  begin
    ErrorText := 'не вдалося створити теку для результату компіляції';
    Exit;
  end;
  BuiltFile := IncludeTrailingPathDelimiter(FullOutputDir) + OutputName;
  if FileExists(BuiltFile) or DirectoryExists(BuiltFile) or IsLink(BuiltFile) then
  begin
    ErrorText := 'вихідний файл уже існує, не перезаписую: ' + BuiltFile;
    Exit;
  end;

  DefineCount := BuildDefinesCount(DefinesCsv);
  SetLength(Parameters, 6 + DefineCount);
  Parameters[0] := '-o';
  Parameters[1] := BuiltFile;
  Parameters[2] := '-T' + CodeTarget;
  Parameters[3] := '-Fu';
  Parameters[4] := FullSourceDir;
  for I := 0 to DefineCount - 1 do
    Parameters[5 + I] := '-d' + BuildDefineAt(DefinesCsv, I);
  Parameters[5 + DefineCount] := ProjectFile;
  if not RunCapture(CompilerPath, FullSourceDir, Parameters,
    CompilerLog, ExitCode, ErrorText) then
  begin
    if ErrorText = '' then
      ErrorText := Trim(CompilerLog);
    Exit;
  end;

  if ExitCode <> 0 then
  begin
    ErrorText := Trim(CompilerLog);
    if ErrorText = '' then
      ErrorText := 'Кісточка завершилась з кодом ' + IntToStr(ExitCode);
    Exit;
  end;
  if not IsRegularFile(BuiltFile) then
  begin
    ErrorText := 'Кісточка повідомила про успіх, але не створила звичайний файл: ' +
      BuiltFile;
    Exit;
  end;
  CompileKistochkaProjectWithDefinesForTarget := True;
end;

function CompileKistochkaProjectWithDefines(const CompilerPath, SourceDir,
  ProjectFile, OutputDir, OutputName, DefinesCsv: string;
  var CompilerLog, ErrorText: string): Boolean;
begin
  CompileKistochkaProjectWithDefines := CompileKistochkaProjectWithDefinesForTarget(
    CompilerPath, SourceDir, ProjectFile, OutputDir, OutputName, DefinesCsv,
    'linux', CompilerLog, ErrorText);
end;

function CompileKistochkaProject(const CompilerPath, SourceDir, ProjectFile,
  OutputDir, OutputName: string; var CompilerLog, ErrorText: string): Boolean;
begin
  CompileKistochkaProject := CompileKistochkaProjectWithDefines(CompilerPath,
    SourceDir, ProjectFile, OutputDir, OutputName, '', CompilerLog, ErrorText);
end;

end.
