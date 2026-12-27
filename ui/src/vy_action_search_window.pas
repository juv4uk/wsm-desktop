{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Вікно "Знайти дію": адаптер пошуку над єдиною моделлю дій (ADR 0034).

  Пошук не володіє ні списком дій, ні вікном. Список дає vy_app (проєкції
  програм у Кроні), вікном володіє vy_wm. Тут живе тільки те, що належить
  пошуку: запит, відбір рядків, підпис із затвердженою клавішею та позначка
  обрізки. Тому правила пошуку можна перевірити без віконного менеджера, а
  саме вікно лишається в vy_wm.

  Стан (TActionSearchModel) оголошує vy_wm: це стан вікна. Модуль його лише
  наповнює, тож залежність іде в один бік - vy_wm викликає адаптер.
}
unit vy_action_search_window;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  vy_wm_types,
  vy_ctrl, vy_wm;

const
  { Номери елементів діалогу, який будує ActionSearchBuildDialog:
    0 підпис, 1 поле запиту, 2 підпис, 3 список, 4-5 кнопки. }
  ActionSearchFieldControl = 1;
  ActionSearchListControl = 3;

  ActionSearchWinW = 250;
  ActionSearchWinH = 166;
  ActionSearchTitle = 'Знайти дію';
  { Висота списку в пікселях: 90 / ListRowH(10) дає 8 видимих рядків. }
  ActionSearchListH = 90;

type
  { Чи живе вікно-власник дії. Пошук не знає про TWm: відповідь дає той, хто
    вікном володіє, тож адаптер лишається без віконного менеджера. }
  TActionSearchOwnerLive = function(App: LongInt; Context: Pointer): Boolean;

procedure ActionSearchModelInit(var M: TActionSearchModel);
{ Будує діалог вікна: підписи, поле, список і кнопки. }
procedure ActionSearchBuildDialog(var D: TDialog);
{ Запит із поля вікна. ShortString, як і поле: байти лишаються байтами
  KOI8-U, тож порівняння з підписами не перекодовує рядок. }
function ActionSearchQueryOf(const D: TDialog): ShortString;
{ Перебудовує модель під запит. False: запит не змінився, рядки ті самі.
  Force = True потрібен при відкритті вікна: поле ще порожнє, а доступність
  дій могла змінитися, поки вікно було закрите. }
function ActionSearchFill(var M: TActionSearchModel; const Query: ShortString;
  OwnerLive: TActionSearchOwnerLive; Context: Pointer;
  Force: Boolean): Boolean;
{ Рядки списку: дії, а після них - позначка обрізки або порожнього результату. }
function ActionSearchRowCount(const M: TActionSearchModel): LongInt;
function ActionSearchRowText(const M: TActionSearchModel; Row: LongInt): string;

implementation

uses
  vy_os, vy_actions, vy_text, vy_events, vy_app;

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
  DlgLabel(D, 8, 6, 'Назва дії або її ID');
  DlgField(D, 8, 18, 234, '');
  DlgLabel(D, 8, 34, 'Результати');
  DlgList(D, 8, 45, 234, ActionSearchListH);
  DlgButton(D, 8, 141, 108, 'Виконати', 1, True);
  DlgButton(D, 124, 141, 118, 'Закрити', 2, False);
  D.Focus := ActionSearchFieldControl;
end;

function ActionSearchQueryOf(const D: TDialog): ShortString;
begin
  ActionSearchQueryOf := DlgFieldText(D, ActionSearchFieldControl);
end;

{ Підпис сполучення для списку. Реєстр зберігає специфікацію малими літерами
  ("ctrl+shift+p"), а людина бачить її так, як у пунктах меню й у
  docs/UI-SHORTCUTS.md: "Ctrl+Shift+P". Регістр піднімаємо лише в підписі й
  лише в ASCII, тож затверджене сполучення лишається тим самим. ShortString з
  тієї самої причини, що й запит: байти не перекодовуються при склеюванні. }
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
  BindingLabel := S;
end;

{ Скільки ще дій не влізло в рядки. Узгодження з числом: 1 дія, 2-4 дії, 5+ дій.
  ShortString: підпис лишається байтами KOI8-U, як і решта рядків вікна. }
function HiddenText(Hidden: LongInt): ShortString;
begin
  if Hidden = 1 then
    HiddenText := '... ще 1 дія - уточніть запит'
  else if (Hidden >= 2) and (Hidden <= 4) then
    HiddenText := '... ще ' + OsIntToStr(Hidden) + ' дії - уточніть запит'
  else
    HiddenText := '... ще ' + OsIntToStr(Hidden) + ' дій - уточніть запит';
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
  { Hint саме ShortString: у string підпис із джерела отримав би кодову
    сторінку літерала, і склеювання перекодувало б кирилицю в "?". }
  Hint: ShortString;
  Tail: string;
  Live, Enabled: Boolean;
begin
  ActionSearchFill := False;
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
    { AppAdopt-дії потребують живого вікна-власника: команда без свого
      редактора, Командера чи Інсталятора не має виконавця. }
    Live := True;
    if (Hit.App < AppFirstUser) and Assigned(OwnerLive) then
      Live := OwnerLive(Hit.App, Context);
    { Вимкнена дія лишається видимою: людина бачить причину, а не порожній список. }
    Enabled := (Spec.Availability = aaEnabled) and Live;
    Inc(M.Matched);
    if M.Count >= ActionSearchRows then
      Continue;

    { Підпис рядка: "дія [клавіша]" і, для вимкненої, причина. Назва програми
      стоїть спереду лише тоді, коли рядок влазить цілком: рядок списку - це
      47 байтів (string[47] у vy_ctrl). Інакше причину зберігаємо, а назву
      програми відкидаємо, бо людина має бачити, чому дія сіра, а не обрізане
      посеред слова пояснення. }
    EntryText := Spec.Caption;
    if Spec.Shortcut.Present then
      EntryText := EntryText + ' [' + BindingLabel(Spec.Shortcut.Key,
        Spec.Shortcut.Modifiers) + ']';
    if not Enabled then
    begin
      Hint := Spec.DisabledReason;
      if (Hint = '') and (not Live) then
        Hint := 'відкрийте програму';
      if Hint = '' then
        Hint := 'недоступно';
      { Причина мусить дійти до людини ЦІЛОЮ. У UTF-8 рядок став удвічі
        довшим за байтами, і просте дописування причини з подальшою
        обрізкою з'їдало саме її ('Відкрити налаштування - відкрийте
        програму' - 78 байтів на 47). Тому ріжемо підпис дії, а хвіст
        лишаємо. }
      Tail := ' - ' + Hint;
      if Length(Tail) >= ActionSearchRowMax then
        EntryText := Utf8SafeTruncate(Tail, ActionSearchRowMax)
      else if Length(EntryText) + Length(Tail) > ActionSearchRowMax then
        EntryText := Utf8SafeTruncate(EntryText,
          ActionSearchRowMax - Length(Tail) - 3) + '...' + Tail
      else
        EntryText := EntryText + Tail;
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
    { Обрізка позначена явно: людина бачить, що збігів більше, ніж рядків,
      і може уточнити запит замість здогадок про решту. }
    M.Truncated := True;
    Hidden := M.Matched - M.Count;
    M.Note := HiddenText(Hidden);
  end
  else if M.Count = 0 then
    if Query = '' then
      M.Note := 'Введіть назву або ID дії'
    else
      M.Note := 'Нічого не знайдено';
  ActionSearchFill := True;
end;

function ActionSearchRowCount(const M: TActionSearchModel): LongInt;
begin
  ActionSearchRowCount := M.Count;
  if M.Note <> '' then
    Inc(ActionSearchRowCount);
end;

function ActionSearchRowText(const M: TActionSearchModel; Row: LongInt): string;
begin
  if (Row >= 0) and (Row < M.Count) then
    ActionSearchRowText := M.Entries[Row].Text
  else if (Row = M.Count) and (M.Note <> '') then
    ActionSearchRowText := M.Note
  else
    ActionSearchRowText := '';
end;

end.
