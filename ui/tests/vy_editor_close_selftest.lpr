{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест захисту в╕кна редактора в╕д випадкового закриття.

  Перев╕ря╓ те, чого не було: хрестик в╕кна закривав редактор ╕з
  незбереженими зм╕нами, тод╕ як клав╕атурний шлях ╖х захищав. Людина
  втрачала роботу, не отримавши жодного попередження. }
program vy_editor_close_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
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

{ Кл╕к по хрестику в╕кна Idx - прямокутник узятий ╕з само╖ реал╕зац╕╖
  (X у [X+W-11, X+W-4), Y у [Y+1, Y+8)). }
procedure ClickClose(Id: LongInt);
begin
  WmPointerDown(Wm, Wm.Win[Id].X + Wm.Win[Id].W - 8, Wm.Win[Id].Y + 4, Damage);
end;

begin
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  Checks := 0;
  Failed := 0;

  WmInit(Wm, 640, 400);
  SetLength(Damage, 0);
  EditorHostBind;
  EditorOpenMemory(Wm, 'demo.pas', 'unit Demo;'#10'end.'#10, Damage);

  { Одразу п╕сля в╕дкриття редактор - верхн╓ в╕кно. WindowIndex не
    експортований з vy_editor, тому беремо його прямо з менеджера. }
  Idx := Wm.Count - 1;
  Check(Idx >= 0, 'редактор в╕дкрито');
  B := EditorBuffer;
  Check(B <> nil, 'буфер доступний');

  { 1. Незм╕нений документ закривати можна - ╕накше захист заважав би
       звичайн╕й робот╕. }
  Check(not EditModified(B^), 'св╕жий документ не позначено зм╕неним');
  Check(EditorCloseAllowedFor(Wm, Idx, Damage),
    'незм╕нений: закрити можна');

  { 2. Зм╕нений - не можна. }
  { EditSetText завантажу╓ ц╕лий буфер ╕ навмисно лиша╓ його
    НЕзм╕неним - це в╕дкриття файла, не правка. Щоб д╕йсно зм╕нити,
    треба вставити символ, як це робить людина. }
  EditType(B^, 'X');
  Check(EditModified(B^), 'п╕сля правки буфер позначено зм╕неним');
  Check(not EditorCloseAllowedFor(Wm, Idx, Damage),
    'зм╕нений: закрити НЕ можна');

  { 3. Перев╕рка прив'язана до КОНКРЕТНОГО в╕кна: чужий ╕ндекс не
       блоку╓ться, нав╕ть коли буфер зм╕нений. Саме цього не вм╕ла
       стара EditorCloseAllowed - вона дивилась лише на активне в╕кно. }
  Check(EditorCloseAllowedFor(Wm, Idx + 1, Damage),
    'чуже в╕кно не блоку╓ться зм╕нами редактора');
  Check(EditorCloseAllowedFor(Wm, -1, Damage),
    'не╕снуюче в╕кно не блоку╓ться');

  { 4. П╕сля збереження - знову можна. Доводить, що заборона прив'язана
       до EditModified, а не до самого факту в╕дкритого редактора. }
  EditMarkSaved(B^);
  Check(EditorCloseAllowedFor(Wm, Idx, Damage),
    'п╕сля збереження: закрити можна');

  { 5. Головне: хрестик б╕льше не закрива╓ зм╕нений редактор. }
  { Знову EditType, а не EditSetText: завантаження тексту лиша╓ буфер
    незм╕неним, ╕ тод╕ перев╕рявся б не захист, а його в╕дсутн╕сть. }
  EditType(B^, 'Y');
  Before := Wm.Count;
  ClickClose(Idx);
  Check(Wm.Count = Before, 'хрестик не закрив зм╕нений редактор');
  Check(Pos('Незбережен╕', EditorStatusText) > 0,
    'в╕дмова назива╓ причину');

  { 6. А збережений - закрива╓. ╤накше захист перетворився б на пастку. }
  B := EditorBuffer;
  EditMarkSaved(B^);
  Before := Wm.Count;
  ClickClose(Idx);
  Check(Wm.Count = Before - 1, 'хрестик закрив збережений редактор');

  WriteLn;
  WriteLn('Перев╕рок: ', Checks, ', провал╕в: ', Failed);
  if Failed = 0 then
    WriteLn('РЕЗУЛЬТАТ: OK')
  else
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
end.
