{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Дії програми з пакета.

  Програма, встановлена як пакет, оголошує свої дії в те саме меню,
  що й система. Щоб чужі дії не зіткнулись із системними й між собою,
  кожна дія отримує префікс пакета: pkg.<ідентифікатор>.

  Правила:
    - ідентифікатор пакета не може бути порожнім;
    - префікс system. зарезервований за системою;
    - повторна реєстрація того самого ідентифікатора — відмова,
      а не мовчазна заміна: тихо перетирати чужу дію гірше, ніж
      голосно відмовитись. }

unit vy_actions_package;

{$mode objfpc}{$H+}

interface

uses
  vy_actions, vy_package_id;

type
  { Префікс дій пакета: 'pkg.' + ідентифікатор (до 103) + '.'. }
  TPackagePrefix = string[127];

const
  PackagePrefix = 'pkg.';
  ReservedPrefix = 'system.';

{ Префікс дій пакета: pkg.<id>. }
function PackageActionPrefix(const PackageId: TPackageId): TPackagePrefix;

{ Реєструє набір дій пакета. Ідентифікатори переписуються з префіксом.
  Повертає False на першій же відмові; уже зареєстровані до неї дії
  лишаються в реєстрі — відкату немає, і це свідомо: реєстр — не
  транзакція. }
function RegisterPackageActions(var Registry: TActionRegistry;
  const PackageId: TPackageId; const Specs: TActionRegistry;
  out Error: TActionError): Boolean;

implementation

function PackageActionPrefix(const PackageId: TPackageId): TPackagePrefix;
begin
  Result := PackagePrefix + PackageId + '.';
end;

function RegisterPackageActions(var Registry: TActionRegistry;
  const PackageId: TPackageId; const Specs: TActionRegistry;
  out Error: TActionError): Boolean;
var
  i: LongInt;
  Spec: TActionSpec;
  Prefix: TPackagePrefix;
  NewId: TActionIdentifier;
begin
  Error := '';
  if (Specs.Count < 0) or (Specs.Count > ActionMax) then
  begin
    Error := 'Пошкоджений лічильник переліку дій пакета';
    Exit(False);
  end;

  if PackageId = '' then
  begin
    Error := 'Порожній ідентифікатор пакета';
    Exit(False);
  end;

  Prefix := PackageActionPrefix(PackageId);

  for i := 0 to Specs.Count - 1 do
  begin
    if Specs.Items[i].Identifier = '' then
    begin
      Error := 'Дія без ідентифікатора';
      Exit(False);
    end;

    { Префікс system. належить системі — пакет не може його зайняти. }
    if Pos(ReservedPrefix, Specs.Items[i].Identifier) = 1 then
    begin
      Error := 'Ідентифікатор зарезервований за системою: '
        + Specs.Items[i].Identifier;
      Exit(False);
    end;

    NewId := Prefix + Specs.Items[i].Identifier;
    if ActionRegistryFindId(Registry, NewId) >= 0 then
    begin
      Error := 'Дія вже є в реєстрі: ' + NewId;
      Exit(False);
    end;

    Spec := Specs.Items[i];
    Spec.Identifier := NewId;
    if not ActionRegistryRegister(Registry, Spec, Error) then
      Exit(False);
  end;

  Result := True;
end;

end.
