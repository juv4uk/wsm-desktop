{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Дії Bazar для системи: покоління, збірка, образ (ADR 0050, #3531).

  Оголошення дій від джерела bazar для Крони. Кожна дія відповідає справжній
  підкоманді "bazar system ..." із tools/pascal/bazar.pas - жодної вигаданої
  команди тут немає:
    system.bazar.current   bazar system current КАТАЛОГ
    system.bazar.switch    bazar system switch КАТАЛОГ --generation N
    system.bazar.rollback  bazar system rollback КАТАЛОГ
    system.bazar.verify    bazar system verify МАНІФЕСТ ІНДЕКС
    system.bazar.build     bazar system build ДЕКЛАРАЦІЯ --root СХОВИЩЕ --out КЕШ
    system.bazar.image     bazar system image КЕШ ОБРАЗ --identity ... --hw-confirmed
    system.bazar.interface bazar system interface ДЕКЛАРАЦІЯ

  Поза цим зрізом лишилися ще чотири підкоманди з того самого help-тексту:
  manifest, config, verify-hw і profile. Вони існують у Bazar, але дій у Кроні
  ще не мають - це наступні зрізи, а не вигадані зараз імена.

  Самого виконання тут немає: ні процесу, ні запису файлів. Це модель - що
  показати, чи доступно і чому ні. Виконавця в Кроні ще немає, тож дія, якій
  нічого не бракує, однаково лишається сірою: у Вишні немає консолі, а набрати
  команду Bazar нічим (правило власника: усе керування лише через інтерфейс).

  Як і в vy_actions_system, вимкнену дію не можна ховати: людина має бачити, що
  дія існує, і розуміти, чому вона сіра. Тому причина завжди названа. }
unit vy_actions_bazar;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  vy_actions;

const
  BazarActionCurrent = 'system.bazar.current';
  BazarActionSwitch = 'system.bazar.switch';
  BazarActionRollback = 'system.bazar.rollback';
  BazarActionVerify = 'system.bazar.verify';
  BazarActionBuild = 'system.bazar.build';
  BazarActionImage = 'system.bazar.image';
  BazarActionInterface = 'system.bazar.interface';
  BazarActionCount = 7;
  BazarActionSourceId = 'bazar';

  { Причини, чому дія недоступна. }
  ReasonNoGeneration = 'Немає жодного покоління системи';
  ReasonNoDeclaration = 'Немає декларації системи';
  ReasonHwNotConfirmed = 'Апаратний клас машини не підтверджено';
  ReasonNoKistochka = 'Немає компілятора Кісточки';
  ReasonNoConsole = 'Вишня без консолі: виконавця дій ще немає';

type
  { Що вже є на машині. Нульовий запис - нічого немає: усі дії сірі з причиною. }
  TBazarCapability = record
    GenerationPresent: Boolean;   { є активне покоління системи }
    DeclarationPresent: Boolean;  { є декларація системи }
    HwConfirmed: Boolean;         { апаратний клас машини підтверджено }
    KistochkaAvailable: Boolean;  { є компілятор Кісточка }
  end;

  TBazarActionSpecs = array[0..BazarActionCount - 1] of TActionSpec;

{ Чи доступна дія за цією можливістю. Невідомий ідентифікатор - False:
  fail-closed, вигаданої дії не буває доступної. }
function BazarActionAvailable(const Capability: TBazarCapability;
  const Id: TActionIdentifier): Boolean;

{ Причина, чому дія недоступна. Повертає щось і тоді, коли можливість повна
  (ReasonNoConsole): викликати треба ЛИШЕ для вимкненої дії, як і
  SystemActionsReason у vy_actions_system. }
function BazarActionReason(const Capability: TBazarCapability;
  const Id: TActionIdentifier): TActionReason;

{ Формує сім описів без створення повного TActionRegistry на стеку. }
function BuildBazarActionSpecs(const Capability: TBazarCapability;
  var Specs: TBazarActionSpecs; var Error: TActionError): Boolean;

{ Реєструє всі сім дій від джерела askService/bazar. Повертає False, якщо
  хоч одна не стала. }
function RegisterBazarActions(var Registry: TActionRegistry;
  const Capability: TBazarCapability; var Error: TActionError): Boolean;

implementation

function MakeBazarAction(const Id: TActionIdentifier; const Caption: TActionCaption;
  const Capability: TBazarCapability; Order: LongInt): TActionSpec;
begin
  MakeBazarAction := Default(TActionSpec);
  MakeBazarAction.Identifier := Id;
  MakeBazarAction.Caption := Caption;
  MakeBazarAction.Shortcut.Present := False;
  MakeBazarAction.Shortcut.Key := 0;
  MakeBazarAction.Shortcut.Modifiers := 0;
  if BazarActionAvailable(Capability, Id) then
  begin
    MakeBazarAction.Availability := aaEnabled;
    MakeBazarAction.DisabledReason := '';
  end
  else
  begin
    MakeBazarAction.Availability := aaDisabled;
    MakeBazarAction.DisabledReason := BazarActionReason(Capability, Id);
  end;
  MakeBazarAction.Checked := False;
  MakeBazarAction.Group := 'bazar';
  MakeBazarAction.Order := Order;
  MakeBazarAction.Contexts := [acDesk, acWindow];
end;

function BazarActionAvailable(const Capability: TBazarCapability;
  const Id: TActionIdentifier): Boolean;
begin
  if Id = BazarActionBuild then
    { Декларація може містити пакети з compiler.N=kistochka: без Кісточки
      збірка такої декларації відмовляє (bazar_system_build, ValidateSource). }
    BazarActionAvailable := Capability.DeclarationPresent and
      Capability.KistochkaAvailable
  else if Id = BazarActionImage then
    { Образ пише лише за підтвердженим апаратним класом (--hw-confirmed)
      і за маніфестом покоління. }
    BazarActionAvailable := Capability.HwConfirmed and Capability.GenerationPresent
  else if Id = BazarActionInterface then
    { Друк оголошеного інтерфейсу читає саму декларацію, покоління йому не треба. }
    BazarActionAvailable := Capability.DeclarationPresent
  else if (Id = BazarActionCurrent) or (Id = BazarActionSwitch) or
          (Id = BazarActionRollback) or (Id = BazarActionVerify) then
    BazarActionAvailable := Capability.GenerationPresent
  else
    BazarActionAvailable := False;
end;

function BazarActionReason(const Capability: TBazarCapability;
  const Id: TActionIdentifier): TActionReason;
begin
  if Id = BazarActionBuild then
  begin
    if not Capability.DeclarationPresent then
      BazarActionReason := ReasonNoDeclaration
    else if not Capability.KistochkaAvailable then
      BazarActionReason := ReasonNoKistochka
    else
      BazarActionReason := ReasonNoConsole;
  end
  else if Id = BazarActionImage then
  begin
    if not Capability.HwConfirmed then
      BazarActionReason := ReasonHwNotConfirmed
    else if not Capability.GenerationPresent then
      BazarActionReason := ReasonNoGeneration
    else
      BazarActionReason := ReasonNoConsole;
  end
  else if Id = BazarActionInterface then
  begin
    if not Capability.DeclarationPresent then
      BazarActionReason := ReasonNoDeclaration
    else
      BazarActionReason := ReasonNoConsole;
  end
  else if (Id = BazarActionCurrent) or (Id = BazarActionSwitch) or
          (Id = BazarActionRollback) or (Id = BazarActionVerify) then
  begin
    if not Capability.GenerationPresent then
      BazarActionReason := ReasonNoGeneration
    else
      BazarActionReason := ReasonNoConsole;
  end
  else
    BazarActionReason := ReasonNoGeneration;
end;

function BuildBazarActionSpecs(const Capability: TBazarCapability;
  var Specs: TBazarActionSpecs; var Error: TActionError): Boolean;
var
  I: LongInt;
begin
  Error := '';
  Specs[0] := MakeBazarAction(BazarActionCurrent, 'Активне покоління',
    Capability, 10);
  Specs[1] := MakeBazarAction(BazarActionSwitch, 'Перемкнути покоління',
    Capability, 20);
  Specs[2] := MakeBazarAction(BazarActionRollback, 'Відкотити покоління',
    Capability, 30);
  Specs[3] := MakeBazarAction(BazarActionVerify, 'Звірити маніфест із кешем',
    Capability, 40);
  Specs[4] := MakeBazarAction(BazarActionBuild, 'Зібрати покоління',
    Capability, 50);
  Specs[5] := MakeBazarAction(BazarActionImage, 'Записати образ системи',
    Capability, 60);
  Specs[6] := MakeBazarAction(BazarActionInterface, 'Оголошений інтерфейс',
    Capability, 70);
  BuildBazarActionSpecs := True;
  for I := Low(Specs) to High(Specs) do
    if not ActionSpecValidate(Specs[I], Error) then
      begin BuildBazarActionSpecs := False; Exit; end;
end;

function RegisterBazarActions(var Registry: TActionRegistry;
  const Capability: TBazarCapability; var Error: TActionError): Boolean;
var
  Specs: TBazarActionSpecs;
  Source: TActionSource;
  I: LongInt;
begin
  Error := '';
  if not BuildBazarActionSpecs(Capability, Specs, Error) then
    begin RegisterBazarActions := False; Exit; end;
  if not ActionSourceCreate(askService, BazarActionSourceId, Source, Error) then
    begin RegisterBazarActions := False; Exit; end;
  for I := Low(Specs) to High(Specs) do
    if not ActionRegistryRegisterFromSource(Registry, Source, Specs[I], Error) then
      begin RegisterBazarActions := False; Exit; end;
  RegisterBazarActions := True;
end;

end.
