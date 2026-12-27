{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Дії програми з пакета.

  Програма, встановлена як пакет, оголошує свої дії в те саме меню,
  що й система. Щоб чужі дії не зіткнулись із системними й між собою,
  кожна дія отримує префікс пакета: pkg.<ідентифікатор>.

  Правила:
    - ідентифікатор пакета не може бути порожнім;
    - префікс system. зарезервований за системою;
    - повторна реєстрація того самого ідентифікатора - відмова,
      а не мовчазна заміна: тихо перетирати чужу дію гірше, ніж
      голосно відмовитись. }

unit vy_actions_package;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  vy_actions, vy_package_id, vy_card, vy_cmd, vy_events;

type
  { Префікс дій пакета: 'pkg.' + ідентифікатор (до 103) + '.'. }
  TPackagePrefix = string[127];

const
  PackagePrefix = 'pkg.';
  ReservedPrefix = 'system.';

  { Стеля дій, яку може оголосити одна картка: меню й пункти вже обмежені в vy_card
    (10 меню × 16 пунктів), але реєстр дій має власну стелю, і вона менша. }
  CardActionMax = ActionMax;

{ Префікс дій пакета: pkg.<id>. }
function PackageActionPrefix(const PackageId: TPackageId): TPackagePrefix;

{ Реєструє набір дій пакета. Ідентифікатори переписуються з префіксом.
  Повертає False на першій же відмові; уже зареєстровані до неї дії
  лишаються в реєстрі - відкату немає, і це свідомо: реєстр - не
  транзакція. }
function RegisterPackageActions(var Registry: TActionRegistry;
  const PackageId: TPackageId; const Specs: array of TActionSpec;
  var Error: TActionError): Boolean;

{ Пункти меню з картки стають діями моделі. Це єдине місце, де оголошення пакета
  звіряється з системою, і кожна відмова - текст із причиною, а не мовчазне відкидання:
    - меню без заголовка - відмова;
    - порожній підпис - відмова (межі довжин уже перевірив розбір картки);
    - скорочення, зайняте стандартною командою (vy_cmd), - відмова: системна клавіша
      не належить програмі й не віддається пакетові;
    - те саме скорочення двічі в одній картці - відмова;
    - той самий ідентифікатор двічі в одній картці - відмова;
    - більше ніж CardActionMax дій або буфер менший за оголошення - відмова;
    - розділювач дією не стає (їх не рахуємо).

  Затверджений перелік сполучень (vy_cmd.AppSpecApproved) тут НЕ застосовується, і це
  свідомо: він описує вбудовані програми (vy_app.Declare, vy_wm). Пакет оголошує своє
  меню у власній картці, тож його скорочення вільне, поки не займає системну клавішу й
  не повторюється в тій самій картці. Зіткнення з дією вбудованої програми ловить той,
  хто прив'язує меню пакета до реєстру: у нього є RegFind і весь реєстр. }
function CardMenuActionSpecs(const Card: TCard; var Specs: array of TActionSpec;
  var Count: LongInt; var Error: TActionError): Boolean;

{ Те саме плюс реєстрація під префіксом пакета: програма далі бачить лише
  ідентифікатори pkg.<id>.<команда>, а не чужі дії. }
function CardMenuActionsRegister(var Registry: TActionRegistry;
  const Card: TCard; var Error: TActionError): Boolean;

{ Ідентифікатор вибраного пункту, який дістає програма з пакета (#1702).

  Система віддає програмі лише ідентифікатор вибраної дії - без підпису,
  скорочення й стану, тобто без TActionSpec. Відмови з поясненням:
    - порожній вибір - нема чого віддавати;
    - вибрана дія не з цього пакета (інший префікс pkg.<id>.) - чужий пункт
      програмі не належить;
    - вибраної дії немає в реєстрі - система не може віддати те, чого не
      оголошено.
  ActionId - хвіст після pkg.<id>., тобто власна команда програми. }
function PackageSelectedActionId(const Registry: TActionRegistry;
  const PackageId: TPackageId; const Selected: string;
  var ActionId: string; var Error: TActionError): Boolean;

implementation

function PackageActionPrefix(const PackageId: TPackageId): TPackagePrefix;
begin
  PackageActionPrefix := PackagePrefix + PackageId + '.';
end;

function RegisterPackageActions(var Registry: TActionRegistry;
  const PackageId: TPackageId; const Specs: array of TActionSpec;
  var Error: TActionError): Boolean;
var
  i: LongInt;
  Spec: TActionSpec;
  Prefix: TPackagePrefix;
  NewId: TActionIdentifier;
begin
  Error := '';
  if PackageId = '' then
  begin
    Error := 'Порожній ідентифікатор пакета';
    RegisterPackageActions := False; Exit;
  end;

  Prefix := PackageActionPrefix(PackageId);

  for i := 0 to High(Specs) do
  begin
    if Specs[i].Identifier = '' then
    begin
      Error := 'Дія без ідентифікатора';
      RegisterPackageActions := False; Exit;
    end;

    { Префікс system. належить системі - пакет не може його зайняти. }
    if Pos(ReservedPrefix, Specs[i].Identifier) = 1 then
    begin
      Error := 'Ідентифікатор зарезервований за системою: '
        + Specs[i].Identifier;
      RegisterPackageActions := False; Exit;
    end;

    NewId := Prefix + Specs[i].Identifier;
    if ActionRegistryFindId(Registry, NewId) >= 0 then
    begin
      Error := 'Дія вже є в реєстрі: ' + NewId;
      RegisterPackageActions := False; Exit;
    end;

    Spec := Specs[i];
    Spec.Identifier := NewId;
    if not ActionRegistryRegister(Registry, Spec, Error) then
      begin RegisterPackageActions := False; Exit; end;
  end;

  RegisterPackageActions := True;
end;

{ Коротке десяткове число для тексту відмови: TActionError це string[127], тож
  зайвих бібліотек і форматування тут не треба. }
function Num(V: LongInt): string;
var
  S: string;
begin
  if V = 0 then
    begin Num := '0'; Exit; end;
  S := '';
  while V > 0 do
  begin
    S := Chr(Ord('0') + (V mod 10)) + S;
    V := V div 10;
  end;
  Num := S;
end;

{ Індекс стандартної команди, чия клавіша збігається, або -1. }
function StandardUsesKey(Key, Mods: LongInt): LongInt;
var
  I, K, M: LongInt;
begin
  StandardUsesKey := -1;
  for I := 0 to StandardCount - 1 do
    if ParseBinding(StandardSpec(I), K, M) and (K = Key) and (M = Mods) then
    begin
      StandardUsesKey := I;
      Exit;
    end;
end;

function CardMenuActionSpecs(const Card: TCard; var Specs: array of TActionSpec;
  var Count: LongInt; var Error: TActionError): Boolean;
var
  M, I, N, Key, Mods, Std: LongInt;
  Spec: TActionSpec;
  Where: string;
begin
  CardMenuActionSpecs := False;
  Count := 0;
  Error := '';
  if Length(Card.Id) > ActionGroupMax then
  begin
    Error := 'ідентифікатор пакета довший за ' + Num(ActionGroupMax) + ' байтів';
    Exit;
  end;
  for M := 0 to Card.MenuCount - 1 do
  begin
    if Card.Menu[M].Title = '' then
    begin
      Error := 'меню ' + Num(M + 1) + ': без заголовка';
      Exit;
    end;
    for I := 0 to Card.Menu[M].Count - 1 do
    begin
      if Card.Menu[M].Items[I].Separator then
        Continue;
      Where := 'меню ' + Num(M + 1) + ' пункт ' + Num(I + 1);
      if Count >= CardActionMax then
      begin
        Error := Where + ': картка оголошує більше ніж ' + Num(CardActionMax) + ' дій';
        Exit;
      end;
      if Count > High(Specs) then
      begin
        Error := Where + ': буфер дій менший за оголошення картки';
        Exit;
      end;
      Spec := Default(TActionSpec);
      Spec.Identifier := Card.Menu[M].Items[I].Command;
      Spec.Caption := Card.Menu[M].Items[I].Text;
      { Група дії - токен власника (ідентифікатор пакета), а не заголовок меню:
        модель дій вимагає ASCII lower-case токен, а заголовок меню лишається в
        картці й показується тим, хто будує меню. }
      Spec.Group := Card.Id;
      Spec.Order := I;
      Spec.Availability := aaEnabled;
      Spec.Contexts := [acWindow];
      Spec.Shortcut.Present := False;
      if Card.Menu[M].Items[I].Hint <> '' then
      begin
        if not ParseBinding(Card.Menu[M].Items[I].Hint, Key, Mods) then
        begin
          Error := Where + ': скорочення не розбирається';
          Exit;
        end;
        Std := StandardUsesKey(Key, Mods);
        if Std >= 0 then
        begin
          Error := Where + ': скорочення належить стандартній команді';
          Exit;
        end;
        for N := 0 to Count - 1 do
          if Specs[N].Shortcut.Present and (Specs[N].Shortcut.Key = Key) and
            (Specs[N].Shortcut.Modifiers = Mods) then
          begin
            Error := Where + ': скорочення вже зайняте іншим пунктом картки';
            Exit;
          end;
        Spec.Shortcut.Present := True;
        Spec.Shortcut.Key := Key;
        Spec.Shortcut.Modifiers := Mods;
      end;
      for N := 0 to Count - 1 do
        if Specs[N].Identifier = Spec.Identifier then
        begin
          Error := Where + ': команда вже оголошена в картці';
          Exit;
        end;
      if not ActionSpecValidate(Spec, Error) then
      begin
        Error := Where + ': ' + Error;
        Exit;
      end;
      Specs[Count] := Spec;
      Inc(Count);
    end;
  end;
  CardMenuActionSpecs := True;
end;

function CardMenuActionsRegister(var Registry: TActionRegistry;
  const Card: TCard; var Error: TActionError): Boolean;
var
  Specs: array[0..CardActionMax - 1] of TActionSpec;
  Slice: array of TActionSpec;
  Count, I: LongInt;
begin
  CardMenuActionsRegister := False;
  Error := '';
  if not CardMenuActionSpecs(Card, Specs, Count, Error) then
    Exit;
  if Count = 0 then
  begin
    Error := 'картка не оголошує жодної дії';
    Exit;
  end;
  SetLength(Slice, Count);
  for I := 0 to Count - 1 do
    Slice[I] := Specs[I];
  CardMenuActionsRegister := RegisterPackageActions(Registry, Card.Id, Slice, Error);
end;

function PackageSelectedActionId(const Registry: TActionRegistry;
  const PackageId: TPackageId; const Selected: string;
  var ActionId: string; var Error: TActionError): Boolean;
var
  Prefix: TPackagePrefix;
  I: LongInt;
begin
  PackageSelectedActionId := False;
  ActionId := '';
  Error := '';
  Prefix := PackageActionPrefix(PackageId);
  if Selected = '' then
  begin
    Error := 'вибраної дії немає: порожній ідентифікатор';
    Exit;
  end;
  if (Length(Selected) <= Length(Prefix)) or
    (Copy(Selected, 1, Length(Prefix)) <> Prefix) then
  begin
    Error := 'дія не належить пакетові ' + PackageId + ': ' + Selected;
    Exit;
  end;
  if ActionRegistryFindId(Registry, Selected) < 0 then
  begin
    Error := 'вибраної дії немає в реєстрі: ' + Selected;
    Exit;
  end;
  I := Length(Prefix) + 1;
  ActionId := Copy(Selected, I, Length(Selected) - I + 1);
  PackageSelectedActionId := True;
end;

end.
