{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Д╕╖ програми з пакета.

  Програма, встановлена як пакет, оголошу╓ сво╖ д╕╖ в те саме меню,
  що й система. Щоб чуж╕ д╕╖ не з╕ткнулись ╕з системними й м╕ж собою,
  кожна д╕я отриму╓ преф╕кс пакета: pkg.<╕дентиф╕катор>.

  Правила:
    - ╕дентиф╕катор пакета не може бути порожн╕м;
    - преф╕кс system. зарезервований за системою;
    - повторна ре╓страц╕я того самого ╕дентиф╕катора - в╕дмова,
      а не мовчазна зам╕на: тихо перетирати чужу д╕ю г╕рше, н╕ж
      голосно в╕дмовитись. }

unit vy_actions_package;

{$mode objfpc}{$H+}

interface

uses
  vy_actions, vy_package_id;

type
  { Преф╕кс д╕й пакета: 'pkg.' + ╕дентиф╕катор (до 103) + '.'. }
  TPackagePrefix = string[127];

const
  PackagePrefix = 'pkg.';
  ReservedPrefix = 'system.';

{ Преф╕кс д╕й пакета: pkg.<id>. }
function PackageActionPrefix(const PackageId: TPackageId): TPackagePrefix;

{ Ре╓стру╓ наб╕р д╕й пакета. ╤дентиф╕катори переписуються з преф╕ксом.
  Поверта╓ False на перш╕й же в╕дмов╕; уже заре╓строван╕ до не╖ д╕╖
  лишаються в ре╓стр╕ - в╕дкату нема╓, ╕ це св╕домо: ре╓стр - не
  транзакц╕я. }
function RegisterPackageActions(var Registry: TActionRegistry;
  const PackageId: TPackageId; const Specs: array of TActionSpec;
  out Error: TActionError): Boolean;

implementation

function PackageActionPrefix(const PackageId: TPackageId): TPackagePrefix;
begin
  Result := PackagePrefix + PackageId + '.';
end;

function RegisterPackageActions(var Registry: TActionRegistry;
  const PackageId: TPackageId; const Specs: array of TActionSpec;
  out Error: TActionError): Boolean;
var
  i: LongInt;
  Spec: TActionSpec;
  Prefix: TPackagePrefix;
  NewId: TActionIdentifier;
begin
  Error := '';
  if PackageId = '' then
  begin
    Error := #$F0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$A6#$C4#$C5#$CE#$D4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2' '#$D0#$C1#$CB#$C5#$D4#$C1'';
    Exit(False);
  end;

  Prefix := PackageActionPrefix(PackageId);

  for i := 0 to High(Specs) do
  begin
    if Specs[i].Identifier = '' then
    begin
      Error := #$E4#$A6#$D1' '#$C2#$C5#$DA' '#$A6#$C4#$C5#$CE#$D4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2#$C1'';
      Exit(False);
    end;

    { Преф╕кс system. належить систем╕ - пакет не може його зайняти. }
    if Pos(ReservedPrefix, Specs[i].Identifier) = 1 then
    begin
      Error := #$B6#$C4#$C5#$CE#$D4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2' '#$DA#$C1#$D2#$C5#$DA#$C5#$D2#$D7#$CF#$D7#$C1#$CE#$C9#$CA' '#$DA#$C1' '#$D3#$C9#$D3#$D4#$C5#$CD#$CF#$C0': '
        + Specs[i].Identifier;
      Exit(False);
    end;

    NewId := Prefix + Specs[i].Identifier;
    if ActionRegistryFindId(Registry, NewId) >= 0 then
    begin
      Error := #$E4#$A6#$D1' '#$D7#$D6#$C5' '#$A4' '#$D7' '#$D2#$C5#$A4#$D3#$D4#$D2#$A6': ' + NewId;
      Exit(False);
    end;

    Spec := Specs[i];
    Spec.Identifier := NewId;
    if not ActionRegistryRegister(Registry, Spec, Error) then
      Exit(False);
  end;

  Result := True;
end;

end.
