{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_actions_bazar: сім дій Bazar у моделі дій, їхні причини
  недоступності й те, що джерело bazar справді під'єднане в Кроні. }
program vy_actions_bazar_selftest;
{$mode fpc}{$H+}{$CODEPAGE UTF8}
uses vy_wm_types, {$IFDEF UNIX}cwstring,{$ENDIF} SysUtils, vy_actions,
  vy_actions_bazar, vy_app, vy_cells, vy_wm_core;
var
  Fails, Checks: LongInt;
  R: TActionRegistry;
  E: TActionError;
  Cap: TBazarCapability;
  BazarSource, OtherSource, FoundSource: TActionSource;
  Specs: TBazarActionSpecs;
  Wm: TWm;
  A, I: LongInt;
  Action: TActionSpec;

procedure BlankDraw(var G: TCellGrid); begin end;

procedure Check(const N: string; C: Boolean);
begin
  Inc(Checks);
  if C then WriteLn('  PASS  ', N)
  else begin WriteLn('  FAIL  ', N); Inc(Fails); end;
end;

{ Пошук дії в Кроні без експортованого AppKronaFindAction. }
function KronaAction(const Id: string; var Found: TActionSpec): Boolean;
var
  Index: LongInt;
  Item: TActionSpec;
begin
  KronaAction := False;
  Found := Default(TActionSpec);
  Index := 0;
  while AppKronaReadAction(Index, Item) do
  begin
    if Item.Identifier = Id then
    begin
      Found := Item;
      KronaAction := True;
      Exit;
    end;
    Inc(Index);
  end;
end;

{ Дія з реєстру за ідентифікатором. }
function RegistryAction(const Id: TActionIdentifier;
  var Found: TActionSpec): Boolean;
var
  Index: LongInt;
begin
  RegistryAction := False;
  Found := Default(TActionSpec);
  Index := ActionRegistryFindId(R, Id);
  if (Index < 0) or (Index >= R.Count) then
    Exit;
  Found := R.Items[Index];
  RegistryAction := True;
end;

begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  Fails := 0;
  Checks := 0;
  WriteLn('== Дії Bazar ==');

  { Нічого немає: усі сім оголошені й усі сірі з причиною. }
  ActionRegistryInit(R);
  Cap := Default(TBazarCapability);
  Check('реєстрація всіх семи дій', RegisterBazarActions(R, Cap, E));
  Check('у реєстрі сім дій', R.Count = BazarActionCount);
  Check('джерело bazar - служба',
    ActionSourceCreate(askService, BazarActionSourceId, BazarSource, E) and
    ActionRegistrySourceAt(R, 0, FoundSource) and
    ActionSourceEqual(FoundSource, BazarSource) and
    ActionRegistrySourceAt(R, 6, FoundSource) and
    ActionSourceEqual(FoundSource, BazarSource));
  Check('усі сім вимкнені',
    (R.Items[0].Availability = aaDisabled) and
    (R.Items[1].Availability = aaDisabled) and
    (R.Items[2].Availability = aaDisabled) and
    (R.Items[3].Availability = aaDisabled) and
    (R.Items[4].Availability = aaDisabled) and
    (R.Items[5].Availability = aaDisabled) and
    (R.Items[6].Availability = aaDisabled));
  Check('ідентифікатори - справжні підкоманди bazar system',
    (R.Items[0].Identifier = BazarActionCurrent) and
    (R.Items[1].Identifier = BazarActionSwitch) and
    (R.Items[2].Identifier = BazarActionRollback) and
    (R.Items[3].Identifier = BazarActionVerify) and
    (R.Items[4].Identifier = BazarActionBuild) and
    (R.Items[5].Identifier = BazarActionImage) and
    (R.Items[6].Identifier = BazarActionInterface));
  Check('група bazar, контексти стіл і вікно',
    (R.Items[0].Group = 'bazar') and
    ActionHasContext(R.Items[0], acDesk) and
    ActionHasContext(R.Items[0], acWindow));
  Check('жодна дія не має клавіші', not R.Items[0].Shortcut.Present);

  { Причини називають те, чого бракує. }
  Check('без покоління причина про покоління',
    RegistryAction(BazarActionCurrent, Action) and
    (Action.DisabledReason = ReasonNoGeneration));
  Check('без декларації причина про декларацію',
    RegistryAction(BazarActionBuild, Action) and
    (Action.DisabledReason = ReasonNoDeclaration));
  Check('без підтвердженого класу причина про апаратне',
    RegistryAction(BazarActionImage, Action) and
    (Action.DisabledReason = ReasonHwNotConfirmed));
  Check('без декларації interface причина про декларацію',
    RegistryAction(BazarActionInterface, Action) and
    (Action.DisabledReason = ReasonNoDeclaration));

  { З'явилося покоління: чотири дії ожили, дві ще ні. }
  Cap.GenerationPresent := True;
  Check('з поколінням current доступна',
    BazarActionAvailable(Cap, BazarActionCurrent));
  Check('з поколінням switch доступна',
    BazarActionAvailable(Cap, BazarActionSwitch));
  Check('з поколінням rollback доступна',
    BazarActionAvailable(Cap, BazarActionRollback));
  Check('з поколінням verify доступна',
    BazarActionAvailable(Cap, BazarActionVerify));
  Check('без декларації build недоступна',
    not BazarActionAvailable(Cap, BazarActionBuild) and
    (BazarActionReason(Cap, BazarActionBuild) = ReasonNoDeclaration));
  Check('без підтвердження image недоступна',
    not BazarActionAvailable(Cap, BazarActionImage) and
    (BazarActionReason(Cap, BazarActionImage) = ReasonHwNotConfirmed));

  { Декларація без Кісточки: збірка сіра зі своєю причиною. }
  Cap.DeclarationPresent := True;
  Check('декларація без Кісточки: build недоступна',
    not BazarActionAvailable(Cap, BazarActionBuild) and
    (BazarActionReason(Cap, BazarActionBuild) = ReasonNoKistochka));
  Check('декларація: interface доступна без покоління',
    BazarActionAvailable(Cap, BazarActionInterface));
  Cap.KistochkaAvailable := True;
  Check('з Кісточкою build доступна',
    BazarActionAvailable(Cap, BazarActionBuild));
  Check('image без підтвердження все ще недоступна',
    not BazarActionAvailable(Cap, BazarActionImage));

  { Апаратний клас підтверджено: image стає доступною. }
  Cap.HwConfirmed := True;
  Check('з підтвердженим класом image доступна',
    BazarActionAvailable(Cap, BazarActionImage));

  { Можливість повна - і все одно причина не порожня: виконавця немає,
    консолі у Вишні немає. Викликати треба лише для вимкненої дії. }
  Check('повна можливість: причина не порожня й про консоль',
    (BazarActionReason(Cap, BazarActionCurrent) = ReasonNoConsole) and
    (Pos('консол', BazarActionReason(Cap, BazarActionImage)) > 0));

  { Повна можливість: усі сім доступні, і реєстр це приймає. }
  ActionRegistryInit(R);
  Check('реєстрація з повною можливістю', RegisterBazarActions(R, Cap, E));
  Check('усі сім доступні',
    (R.Count = BazarActionCount) and
    (R.Items[0].Availability = aaEnabled) and
    (R.Items[5].Availability = aaEnabled) and
    (R.Items[6].Availability = aaEnabled) and
    (R.Items[5].DisabledReason = ''));

  { Невідомий ідентифікатор - чесна відмова, а не доступна вигадка. }
  Check('невідома дія недоступна',
    not BazarActionAvailable(Cap, 'system.bazar.nonexistent'));

  { Власник дії - лише bazar. }
  Check('bazar може оновити власну дію',
    ActionRegistrySetStateFromSource(R, BazarSource, BazarActionSwitch,
      aaDisabled, ReasonNoGeneration, False, E));
  Check('інше джерело не може змінити дію bazar',
    ActionSourceCreate(askKernel, BazarActionSourceId, OtherSource, E) and
    not ActionRegistrySetStateFromSource(R, OtherSource, BazarActionCurrent,
      aaDisabled, 'чужа дія', False, E) and
    (R.Items[0].Availability = aaEnabled));

  { Описання без реєстру: та сама модель. }
  Cap := Default(TBazarCapability);
  Check('BuildBazarActionSpecs без реєстру', BuildBazarActionSpecs(Cap, Specs, E));
  Check('опис current вимкнений з причиною',
    (Specs[0].Identifier = BazarActionCurrent) and
    (Specs[0].Availability = aaDisabled) and
    (Specs[0].DisabledReason = ReasonNoGeneration));

  { Під'єднання в Кроні: vy_app оголошує дії Bazar поруч із power-групою. }
  WmInit(Wm, 320, 200);
  A := AppDefine('Проба', 10, 5, @BlankDraw);
  Check('програму оголошено', A >= 0);
  AppBuildMenu(Wm, A);
  Check('дія current є в Кроні', KronaAction(BazarActionCurrent, Action));
  Check('дія в Кроні вимкнена з причиною про покоління',
    KronaAction(BazarActionCurrent, Action) and
    (Action.Availability = aaDisabled) and
    (Action.DisabledReason = ReasonNoGeneration));
  Check('джерело дії в Кроні - bazar',
    ActionSourceCreate(askService, BazarActionSourceId, OtherSource, E) and
    KronaAction(BazarActionImage, Action) and
    ActionSourceEqual(Action.Source, OtherSource));
  Check('усі сім дій Bazar у Кроні',
    KronaAction(BazarActionSwitch, Action) and
    KronaAction(BazarActionRollback, Action) and
    KronaAction(BazarActionVerify, Action) and
    KronaAction(BazarActionBuild, Action) and
    KronaAction(BazarActionImage, Action) and
    KronaAction(BazarActionInterface, Action));

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Fails]));
  if Fails > 0 then begin WriteLn('РЕЗУЛЬТАТ: FAIL'); Halt(1); end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
