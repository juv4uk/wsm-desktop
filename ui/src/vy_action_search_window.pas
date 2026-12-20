{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  В╕кно "Знайти д╕ю": адаптер пошуку над ╓диною моделлю д╕й (ADR 0034).

  Пошук не волод╕╓ н╕ списком д╕й, н╕ в╕кном. Список да╓ vy_app (про╓кц╕╖
  програм у Крон╕), в╕кном волод╕╓ vy_wm. Тут живе т╕льки те, що належить
  пошуку: запит, в╕дб╕р рядк╕в, п╕дпис ╕з затвердженою клав╕шею та позначка
  обр╕зки. Тому правила пошуку можна перев╕рити без в╕конного менеджера, а
  саме в╕кно лиша╓ться в vy_wm.

  Стан (TActionSearchModel) оголошу╓ vy_wm: це стан в╕кна. Модуль його лише
  наповню╓, тож залежн╕сть ╕де в один б╕к - vy_wm виклика╓ адаптер.
}
unit vy_action_search_window;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

interface

uses
  vy_ctrl, vy_wm;

const
  { Номери елемент╕в д╕алогу, який буду╓ ActionSearchBuildDialog:
    0 п╕дпис, 1 поле запиту, 2 п╕дпис, 3 список, 4-5 кнопки. }
  ActionSearchFieldControl = 1;
  ActionSearchListControl = 3;

  ActionSearchWinW = 250;
  ActionSearchWinH = 166;
  ActionSearchTitle = 'Знайти д╕ю';
  { Висота списку в п╕кселях: 90 / ListRowH(10) да╓ 8 видимих рядк╕в. }
  ActionSearchListH = 90;

type
  { Чи живе в╕кно-власник д╕╖. Пошук не зна╓ про TWm: в╕дпов╕дь да╓ той, хто
    в╕кном волод╕╓, тож адаптер лиша╓ться без в╕конного менеджера. }
  TActionSearchOwnerLive = function(App: LongInt; Context: Pointer): Boolean;

procedure ActionSearchModelInit(var M: TActionSearchModel);
{ Буду╓ д╕алог в╕кна: п╕дписи, поле, список ╕ кнопки. }
procedure ActionSearchBuildDialog(var D: TDialog);
{ Запит ╕з поля в╕кна. ShortString, як ╕ поле: байти лишаються байтами
  KOI8-U, тож пор╕вняння з п╕дписами не перекодову╓ рядок. }
function ActionSearchQueryOf(const D: TDialog): ShortString;
{ Перебудову╓ модель п╕д запит. False: запит не зм╕нився, рядки т╕ сам╕.
  Force = True потр╕бен при в╕дкритт╕ в╕кна: поле ще порожн╓, а доступн╕сть
  д╕й могла зм╕нитися, поки в╕кно було закрите. }
function ActionSearchFill(var M: TActionSearchModel; const Query: ShortString;
  OwnerLive: TActionSearchOwnerLive; Context: Pointer;
  Force: Boolean): Boolean;
{ Рядки списку: д╕╖, а п╕сля них - позначка обр╕зки або порожнього результату. }
function ActionSearchRowCount(const M: TActionSearchModel): LongInt;
function ActionSearchRowText(const M: TActionSearchModel; Row: LongInt): string;

implementation

uses
  SysUtils, vy_actions, vy_text, vy_events, vy_app;

procedure ActionSearchModelInit(var M: TActionSearchModel);
begin
  M.Query := '';
  M.Count := 0;
  M.Matched := 0;
  M.Truncated := False;
  M.Note := '';
end;

procedure ActionSearchBuildDialog(var D: TDialog);
begin
  DlgInit(D);
  D.CancelCmd := 2;
  DlgLabel(D, 8, 6, 'Назва д╕╖ або ╖╖ ID');
  DlgField(D, 8, 18, 234, '');
  DlgLabel(D, 8, 34, 'Результати');
  DlgList(D, 8, 45, 234, ActionSearchListH);
  DlgButton(D, 8, 141, 108, 'Виконати', 1, True);
  DlgButton(D, 124, 141, 118, 'Закрити', 2, False);
  D.Focus := ActionSearchFieldControl;
end;

function ActionSearchQueryOf(const D: TDialog): ShortString;
begin
  Result := DlgFieldText(D, ActionSearchFieldControl);
end;

{ П╕дпис сполучення для списку. Ре╓стр збер╕га╓ специф╕кац╕ю малими л╕терами
  ("ctrl+shift+p"), а людина бачить ╖╖ так, як у пунктах меню й у
  docs/UI-SHORTCUTS.md: "Ctrl+Shift+P". Рег╕стр п╕дн╕ма╓мо лише в п╕дпис╕ й
  лише в ASCII, тож затверджене сполучення лиша╓ться тим самим. ShortString з
  т╕╓╖ само╖ причини, що й запит: байти не перекодовуються при склеюванн╕. }
function BindingLabel(Key, Mods: LongInt): ShortString;
var
  S: string;
  I: LongInt;
  Start: Boolean;
begin
  S := BindingText(Key, Mods);
  Start := True;
  for I := 1 to Length(S) do
  begin
    if Start and (S[I] >= 'a') and (S[I] <= 'z') then
      S[I] := Chr(Ord(S[I]) - 32);
    Start := S[I] = '+';
  end;
  Result := S;
end;

{ Ск╕льки ще д╕й не вл╕зло в рядки. Узгодження з числом: 1 д╕я, 2-4 д╕╖, 5+ д╕й.
  ShortString: п╕дпис лиша╓ться байтами KOI8-U, як ╕ решта рядк╕в в╕кна. }
function HiddenText(Hidden: LongInt): ShortString;
begin
  if Hidden = 1 then
    Result := '... ще 1 д╕я - уточн╕ть запит'
  else if (Hidden >= 2) and (Hidden <= 4) then
    Result := '... ще ' + IntToStr(Hidden) + ' д╕╖ - уточн╕ть запит'
  else
    Result := '... ще ' + IntToStr(Hidden) + ' д╕й - уточн╕ть запит';
end;

function ActionSearchFill(var M: TActionSearchModel; const Query: ShortString;
  OwnerLive: TActionSearchOwnerLive; Context: Pointer;
  Force: Boolean): Boolean;
var
  Results: TAppSearchResult;
  Spec: TActionSpec;
  Hit: TAppSearchHit;
  ProgramName: ShortString;
  Command, I, Hidden: LongInt;
  EntryText: string;
  { Hint саме ShortString: у string п╕дпис ╕з джерела отримав би кодову
    стор╕нку л╕терала, ╕ склеювання перекодувало б кирилицю в "?". }
  Hint: ShortString;
  Live, Enabled: Boolean;
begin
  Result := False;
  if (not Force) and (Query = M.Query) then
    Exit;
  M.Query := Query;
  M.Count := 0;
  M.Matched := 0;
  M.Truncated := False;
  M.Note := '';

  Results := AppSearchActions(Query);
  for I := 0 to Results.Count - 1 do
  begin
    Hit := Results.Hits[I];
    if not AppSearchActionInfo(Hit, ProgramName, Spec, Command) then
      Continue;
    { AppAdopt-д╕╖ потребують живого в╕кна-власника: команда без свого
      редактора, Командера чи ╤нсталятора не ма╓ виконавця. }
    Live := True;
    if (Hit.App < AppFirstUser) and Assigned(OwnerLive) then
      Live := OwnerLive(Hit.App, Context);
    { Вимкнена д╕я лиша╓ться видимою: людина бачить причину, а не порожн╕й список. }
    Enabled := (Spec.Availability = aaEnabled) and Live;
    Inc(M.Matched);
    if M.Count >= ActionSearchRows then
      Continue;

    { П╕дпис рядка: "д╕я [клав╕ша]" ╕, для вимкнено╖, причина. Назва програми
      сто╖ть спереду лише тод╕, коли рядок влазить ц╕лком: рядок списку - це
      47 байт╕в (string[47] у vy_ctrl). ╤накше причину збер╕га╓мо, а назву
      програми в╕дкида╓мо, бо людина ма╓ бачити, чому д╕я с╕ра, а не обр╕зане
      посеред слова пояснення. }
    EntryText := Spec.Caption;
    if Spec.Shortcut.Present then
      EntryText := EntryText + ' [' + BindingLabel(Spec.Shortcut.Key,
        Spec.Shortcut.Modifiers) + ']';
    if not Enabled then
    begin
      Hint := Spec.DisabledReason;
      if (Hint = '') and (not Live) then
        Hint := 'в╕дкрийте програму';
      if Hint = '' then
        Hint := 'недоступно';
      EntryText := EntryText + ' - ' + Hint;
    end;
    if Length(ProgramName) + 2 + Length(EntryText) <= ActionSearchRowMax then
      EntryText := ProgramName + ': ' + EntryText;
    M.Entries[M.Count].App := Hit.App;
    M.Entries[M.Count].ActionIndex := Hit.ActionIndex;
    M.Entries[M.Count].Command := Command;
    M.Entries[M.Count].Enabled := Enabled;
    M.Entries[M.Count].Text := Utf8SafeTruncate(EntryText, ActionSearchRowMax);
    Inc(M.Count);
  end;

  if M.Matched > M.Count then
  begin
    { Обр╕зка позначена явно: людина бачить, що зб╕г╕в б╕льше, н╕ж рядк╕в,
      ╕ може уточнити запит зам╕сть здогадок про решту. }
    M.Truncated := True;
    Hidden := M.Matched - M.Count;
    M.Note := HiddenText(Hidden);
  end
  else if M.Count = 0 then
    if Query = '' then
      M.Note := 'Введ╕ть назву або ID д╕╖'
    else
      M.Note := 'Н╕чого не знайдено';
  Result := True;
end;

function ActionSearchRowCount(const M: TActionSearchModel): LongInt;
begin
  Result := M.Count;
  if M.Note <> '' then
    Inc(Result);
end;

function ActionSearchRowText(const M: TActionSearchModel; Row: LongInt): string;
begin
  if (Row >= 0) and (Row < M.Count) then
    Result := M.Entries[Row].Text
  else if (Row = M.Count) and (M.Note <> '') then
    Result := M.Note
  else
    Result := '';
end;

end.
