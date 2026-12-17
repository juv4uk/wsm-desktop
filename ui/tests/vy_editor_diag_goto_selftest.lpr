{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест кліку по діагностиці: вибір у списку веде на рядок і стовпець (#1474).

  Перевіряється те, що людина бачить очима: після клацання по помилці курсор
  стоїть рівно там, де сказав компілятор. А якщо файл змінено й не збережено —
  редактор не стрибає в інший файл і чесно каже, що спершу треба зберегти. }
program vy_editor_diag_goto_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_region, vy_wm, vy_events, vy_editor, vy_editor_host, vy_editbuf, vy_frame;

const
  Source =
    'program Demo;'#10 +
    'var'#10 +
    '  Total: Integer;'#10 +
    'begin'#10 +
    '  Total := 42;'#10 +
    '  Total := Total + 1;'#10 +
    'end.'#10;

var
  Checks, Failed: LongInt;
  Wm: TWm;
  Damage: TRegion;
  Kind: TEditorIOKind;
  IO: string;

procedure Check(Ok: Boolean; const Name: string);
begin
  Inc(Checks);
  if Ok then
    WriteLn('ok   ', Name)
  else
  begin
    Inc(Failed);
    WriteLn('FAIL ', Name);
  end;
end;

function CursorLine: LongInt;
begin
  Result := EditorBuffer^.Cursor.Line;
end;

function CursorCol: LongInt;
begin
  Result := EditorBuffer^.Cursor.Col;
end;

begin
  Checks := 0;
  Failed := 0;
  WmInit(Wm, 480, 270);
  SetLength(Damage, 0);
  EditorHostBind;

  EditorOpenMemory(Wm, 'demo.pas', Source, Damage);
  Check(EditorIsActive(Wm), 'редактор відкрито');

  { 1. Діагностики з виводу компілятора накопичуються. }
  EditorBuildStarted(Wm, Damage);
  EditorBuildOutputLine('demo.pas(3,5) Error: щось не так', Wm, Damage);
  EditorBuildOutputLine('demo.pas(6,3) Warning: і так теж', Wm, Damage);
  Check(EditorDiagnosticCount = 2, 'дві діагностики з двох рядків виводу');

  { 2. Клік по першій веде рівно на 3:5. }
  EditorNavigateTo('demo.pas', 3, 5, Wm, Damage);
  Check((CursorLine = 3) and (CursorCol = 5), 'перша діагностика → рядок 3, стовпець 5');

  { 3. Клік по другій веде на 6:3. }
  EditorNavigateTo('demo.pas', 6, 3, Wm, Damage);
  Check((CursorLine = 6) and (CursorCol = 3), 'друга діагностика → рядок 6, стовпець 3');

  { 4. Порожній шлях означає «той самий файл». }
  EditorNavigateTo('', 2, 1, Wm, Damage);
  Check((CursorLine = 2) and (CursorCol = 1), 'порожній шлях → поточний файл');

  { 5. Стовпець за кінцем рядка не виносить курсор за межі буфера. }
  EditorNavigateTo('demo.pas', 2, 999, Wm, Damage);
  Check(CursorLine = 2, 'стовпець за кінцем рядка лишає курсор у тому ж рядку');

  { 6. Інший файл при незміненому буфері — це запит на відкриття, а не стрибок. }
  EditorNavigateTo('other.pas', 4, 2, Wm, Damage);
  Check(EditorTakeIORequest(Kind, IO) and (Kind = eioOpen) and (IO = 'other.pas'),
    'інший файл → запит відкрити його');

  { 7. А якщо буфер змінено й не збережено — редактор відмовляється стрибати. }
  EditorHandleKey(Wm, Ord('x'), 0, Damage);
  Check(EditModified(EditorBuffer^), 'буфер справді змінено');
  EditorNavigateTo('third.pas', 1, 1, Wm, Damage);
  Check(EditorStatusText = 'Спершу збережіть змінений файл',
    'змінений буфер → відмова з поясненням');
  Check(not EditorTakeIORequest(Kind, IO), 'після відмови запиту на відкриття немає');

  WriteLn('перевірок: ', Checks, ', помилок: ', Failed);
  if Failed > 0 then
    Halt(1);
end.
