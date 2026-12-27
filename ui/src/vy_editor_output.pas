{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Панель виводу редактора: збирання, запуск програми й діагностики.
  Виділено з vy_editor, щоб той лишався про текст і вікно. Публічні
  EditorBuild*/EditorRun* лишилися в vy_editor тонкими обгортками, а стан
  панелі (EditorOutput) EditorRefresh читає й малює напряму. }
unit vy_editor_output;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  vy_wm_types, vy_region, vy_fpc_diag, vy_tail;

const
  { Скільки діагностик тримає панель і скільки рядків видно водночас. }
  EditorDiagMax = 64;
  EditorDiagVisible = 5;

type
  { Стан панелі виводу - колишні поля TEditorSession. Редактор і далі малює
    панель і читає ці поля, тому стан відкритий, а не за ґетерами. }
  TEditorOutputState = record
    Status: string;
    BuildBusy, BuildAfterSave, BuildRequested, BuildCancelRequested: Boolean;
    BuildPath: string;
    BuildKistochka: Boolean;        { збирати Кісточкою, а не FPC }
    RunAfterBuild, RunRequested, RunBusy, RunStopRequested, ShowOutput: Boolean;
    RunPath: string;
    Output: TTail;          { вивід запущеної програми; тип з vy_tail }
    Diagnostics: array[0..EditorDiagMax - 1] of TFpcDiagnostic;
    DiagnosticCount, SelectedDiagnostic: LongInt;
  end;

var
  EditorOutput: TEditorOutputState;

{ Число в текст і заголовок панелі виводу. }
function Num(N: LongInt): string;
function OutputHeader: string;
{ Тонкі обгортки в vy_editor.pas пересилають виклики сюди; публічний API
  редактора лишається там. }
function EditorTakeBuildRequest(var Path: string): Boolean;
{ True, якщо поточну збірку просили Кісточкою (хост запускає kistochka, не fpc). }
function EditorBuildUsesKistochka: Boolean;
function EditorTakeBuildCancel: Boolean;
procedure EditorBuildStarted(var Wm: TWm; var Damage: TRegion);
procedure EditorBuildOutputLine(const Line: string; var Wm: TWm; var Damage: TRegion);
{ Path - шлях редактора на цю мить: його беруть у Session.Path, бо рядок
  "запустити після збирання" стартує саме цей файл. }
procedure EditorBuildFinished(ExitCode: LongInt; Cancelled: Boolean; var Wm: TWm; var Damage: TRegion;
  const Path: string);
{ "Запустити": спершу збирання, а після успіху хост забирає запит і запускає. }
function EditorTakeRunRequest(var SourcePath: string): Boolean;
function EditorTakeRunStop: Boolean;
procedure EditorRunStarted(var Wm: TWm; var Damage: TRegion);
procedure EditorRunOutputLine(const Line: string; var Wm: TWm; var Damage: TRegion);
procedure EditorRunFinished(ExitCode: LongInt; Stopped: Boolean; var Wm: TWm; var Damage: TRegion);
function EditorRunIsBusy: Boolean;
function EditorRunOutputCount: LongInt;
function EditorRunOutputText(Index: LongInt): string;
{ Перший видимий зараз рядок виводу. }
function EditorRunOutputShown: string;
function EditorStatusText: string;
function EditorBuildIsBusy: Boolean;
function EditorDiagnosticCount: LongInt;

implementation

uses
  vy_editor;

function Num(N: LongInt): string;
begin
  Str(N, Num);
end;

function OutputHeader: string;
var
  First, Last, Old: LongInt;
begin
  Old := EditorOutput.Output.Total - EditorOutput.Output.Count;   { що вже не вмістилося }
  First := TailFirst(EditorOutput.Output, EditorDiagVisible);
  Last := First + EditorDiagVisible;
  if Last > EditorOutput.Output.Count then
    Last := EditorOutput.Output.Count;
  if EditorOutput.Output.Count <= EditorDiagVisible then
    OutputHeader := 'Вивід програми, рядків: ' + Num(EditorOutput.Output.Total)
  else
    OutputHeader := 'Вивід: ' + Num(Old + First + 1) + '-' + Num(Old + Last) + ' з ' + Num(EditorOutput.Output.Total);
end;

function EditorTakeBuildRequest(var Path: string): Boolean;
begin
  EditorTakeBuildRequest := EditorOutput.BuildRequested;
  Path := EditorOutput.BuildPath;
  EditorOutput.BuildRequested := False;
  if EditorTakeBuildRequest then EditorOutput.BuildPath := '';
end;

function EditorBuildUsesKistochka: Boolean;
begin
  EditorBuildUsesKistochka := EditorOutput.BuildKistochka;
end;

function EditorTakeBuildCancel: Boolean;
begin
  EditorTakeBuildCancel := EditorOutput.BuildCancelRequested;
  EditorOutput.BuildCancelRequested := False;
  { Скасувати можна ще до старту процесу: наприклад, поки F9 чекає автозбереження. }
  if EditorTakeBuildCancel and not EditorOutput.BuildBusy then
  begin
    EditorOutput.BuildRequested := False;
    EditorOutput.BuildAfterSave := False;
    EditorOutput.BuildPath := '';
  end;
end;

procedure EditorBuildStarted(var Wm: TWm; var Damage: TRegion);
begin
  EditorOutput.BuildBusy := True;
  EditorOutput.ShowOutput := False;
  EditorOutput.DiagnosticCount := 0;
  EditorOutput.SelectedDiagnostic := -1;
  if EditorOutput.BuildKistochka then
    EditorOutput.Status := 'Кісточка: збирання виконується'
  else
    EditorOutput.Status := 'FPC: збирання виконується';
  EditorRefresh(Wm, Damage);
end;

procedure EditorBuildOutputLine(const Line: string; var Wm: TWm; var Damage: TRegion);
var
  D: TFpcDiagnostic;
  I: LongInt;
begin
  if not FpcDiagnosticParseLine(Line, D) then Exit;
  if EditorOutput.DiagnosticCount = EditorDiagMax then
  begin
    for I := 1 to EditorDiagMax - 1 do
      EditorOutput.Diagnostics[I - 1] := EditorOutput.Diagnostics[I];
    Dec(EditorOutput.DiagnosticCount);
    if EditorOutput.SelectedDiagnostic >= 0 then Dec(EditorOutput.SelectedDiagnostic);
  end;
  EditorOutput.Diagnostics[EditorOutput.DiagnosticCount] := D;
  Inc(EditorOutput.DiagnosticCount);
  EditorRefresh(Wm, Damage);
end;

procedure EditorBuildFinished(ExitCode: LongInt; Cancelled: Boolean;
  var Wm: TWm; var Damage: TRegion; const Path: string);
begin
  EditorOutput.BuildBusy := False;
  if Cancelled then EditorOutput.Status := 'Збирання скасовано'
  else if ExitCode = 0 then EditorOutput.Status := 'Збирання завершено: успіх'
  else EditorOutput.Status := 'Збирання завершено з кодом ' + Num(ExitCode);
  if EditorOutput.RunAfterBuild and (ExitCode = 0) and not Cancelled then
  begin
    EditorOutput.RunPath := Path;
    EditorOutput.RunRequested := True;
    EditorOutput.Status := 'Запускаю...';
  end;
  EditorOutput.RunAfterBuild := False;
  EditorRefresh(Wm, Damage);
end;

function EditorTakeRunRequest(var SourcePath: string): Boolean;
begin
  EditorTakeRunRequest := EditorOutput.RunRequested;
  SourcePath := EditorOutput.RunPath;
  EditorOutput.RunRequested := False;
end;

function EditorTakeRunStop: Boolean;
begin
  EditorTakeRunStop := EditorOutput.RunStopRequested;
  EditorOutput.RunStopRequested := False;
end;

procedure EditorRunStarted(var Wm: TWm; var Damage: TRegion);
begin
  EditorOutput.RunBusy := True;
  EditorOutput.ShowOutput := True;
  TailClear(EditorOutput.Output);
  EditorOutput.Status := 'Програма працює';
  EditorRefresh(Wm, Damage);
end;

procedure EditorRunOutputLine(const Line: string; var Wm: TWm; var Damage: TRegion);
begin
  TailAdd(EditorOutput.Output, Line);
  EditorRefresh(Wm, Damage);
end;

procedure EditorRunFinished(ExitCode: LongInt; Stopped: Boolean;
  var Wm: TWm; var Damage: TRegion);
begin
  EditorOutput.RunBusy := False;
  if Stopped then EditorOutput.Status := 'Програму зупинено'
  else EditorOutput.Status := 'Програма завершилася з кодом ' + Num(ExitCode);
  EditorRefresh(Wm, Damage);
end;

function EditorRunIsBusy: Boolean;
begin
  EditorRunIsBusy := EditorOutput.RunBusy;
end;

function EditorRunOutputCount: LongInt;
begin
  EditorRunOutputCount := EditorOutput.Output.Total;
end;

function EditorRunOutputText(Index: LongInt): string;
begin
  EditorRunOutputText := TailLine(EditorOutput.Output, Index);
end;

function EditorRunOutputShown: string;
begin
  EditorRunOutputShown := TailLine(EditorOutput.Output, TailFirst(EditorOutput.Output, EditorDiagVisible));
end;

function EditorStatusText: string;
begin
  EditorStatusText := EditorOutput.Status;
end;

function EditorBuildIsBusy: Boolean;
begin
  EditorBuildIsBusy := EditorOutput.BuildBusy;
end;

function EditorDiagnosticCount: LongInt;
begin
  EditorDiagnosticCount := EditorOutput.DiagnosticCount;
end;

end.
