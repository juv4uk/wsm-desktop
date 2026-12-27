{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест захисту вікна редактора від випадкового закриття.

  Перевіряє те, чого не було: хрестик вікна закривав редактор із
  незбереженими змінами, тоді як клавіатурний шлях їх захищав. Людина
  втрачала роботу, не отримавши жодного попередження. }
program vy_editor_close_selftest;

{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}

uses
  vy_wm_types,
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, vy_region, vy_wm, vy_editor, vy_editor_host, vy_editbuf, vy_out;

var
  Checks, Failed: LongInt;
  Wm: TWm;
  Damage: TRegion;
  Idx, Before: LongInt;
  B: PEditBuf;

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

{ Клік по хрестику вікна Idx - прямокутник узятий із самої реалізації
  (X у [X+W-11, X+W-4), Y у [Y+1, Y+8)). }
procedure ClickClose(Id: LongInt);
begin
  WmPointerDown(Wm, Wm.Win[Id].X + Wm.Win[Id].W - 8, Wm.Win[Id].Y + 4, Damage);
end;

begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  Checks := 0;
  Failed := 0;

  WmInit(Wm, 640, 400);
  SetLength(Damage, 0);
  EditorHostBind;
  EditorOpenMemory(Wm, 'demo.pas', 'unit Demo;'#10'end.'#10, Damage);

  { Одразу після відкриття редактор - верхнє вікно. WindowIndex не
    експортований з vy_editor, тому беремо його прямо з менеджера. }
  Idx := Wm.Count - 1;
  Check(Idx >= 0, 'редактор відкрито');
  B := EditorBuffer;
  Check(B <> nil, 'буфер доступний');

  { 1. Незмінений документ закривати можна - інакше захист заважав би
       звичайній роботі. }
  Check(not EditModified(B^), 'свіжий документ не позначено зміненим');
  Check(EditorCloseAllowedFor(Wm, Idx, Damage),
    'незмінений: закрити можна');

  { 2. Змінений - не можна. }
  { EditSetText завантажує цілий буфер і навмисно лишає його
    НЕзміненим - це відкриття файла, не правка. Щоб дійсно змінити,
    треба вставити символ, як це робить людина. }
  EditType(B^, 'X');
  Check(EditModified(B^), 'після правки буфер позначено зміненим');
  Check(not EditorCloseAllowedFor(Wm, Idx, Damage),
    'змінений: закрити НЕ можна');

  { 3. Перевірка прив'язана до КОНКРЕТНОГО вікна: чужий індекс не
       блокується, навіть коли буфер змінений. Саме цього не вміла
       стара EditorCloseAllowed - вона дивилась лише на активне вікно. }
  Check(EditorCloseAllowedFor(Wm, Idx + 1, Damage),
    'чуже вікно не блокується змінами редактора');
  Check(EditorCloseAllowedFor(Wm, -1, Damage),
    'неіснуюче вікно не блокується');

  { 4. Після збереження - знову можна. Доводить, що заборона прив'язана
       до EditModified, а не до самого факту відкритого редактора. }
  EditMarkSaved(B^);
  Check(EditorCloseAllowedFor(Wm, Idx, Damage),
    'після збереження: закрити можна');

  { 5. Головне: хрестик більше не закриває змінений редактор. }
  { Знову EditType, а не EditSetText: завантаження тексту лишає буфер
    незміненим, і тоді перевірявся б не захист, а його відсутність. }
  EditType(B^, 'Y');
  Before := Wm.Count;
  ClickClose(Idx);
  Check(Wm.Count = Before, 'хрестик не закрив змінений редактор');
  Check(Pos('Незбережені', EditorStatusText) > 0,
    'відмова називає причину');

  { 6. А збережений - закриває. Інакше захист перетворився б на пастку. }
  B := EditorBuffer;
  EditMarkSaved(B^);
  Before := Wm.Count;
  ClickClose(Idx);
  Check(Wm.Count = Before - 1, 'хрестик закрив збережений редактор');

  WriteLn;
  WriteLn('Перевірок: ', Checks, ', провалів: ', Failed);
  if Failed = 0 then
    WriteLn('РЕЗУЛЬТАТ: OK')
  else
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
end.
