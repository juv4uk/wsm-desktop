{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{
  vy_package_id: граматика ідентифікатора пакета - чиста перевірка рядка.

  Ідентифікатор пакета має вигляд "ім'я-версія-7hex": ім'я (до 63 символів,
  малі літери), версія (до 31 символу, великі теж дозволені) і рівно 7 малих
  hex-символів хешу, розділені дефісами. Той самий ID, що в картці пакета
  (card=1/2) і в теці /bazar, тому граматика мусить бути одна на всіх.

  Юніт навмисно без жодного uses і без типів картки: це правило системи, а не
  частина інтерфейсу картки. Його беруть і ui/src/vy_card.pas (картка пакета),
  і tools/pascal (маніфест, менеджер, залежності), щоб ніхто не тягнув TCard
  і розбір картки заради перевірки одного рядка.
}
{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
unit vy_package_id;

interface

const
  { ім'я (63) + '-' + версія (31) + '-' + 7-hex хеш і роздільники. }
  PackageIdMax = 63 + 1 + 31 + 1 + 7;

type
  { Іменований тип, а не голий string[N]: FPC відмовляє
    "Parameters or result types cannot contain local type", коли
    обмежений рядок стоїть безпосередньо в параметрі чи результаті.
    Без цього юніт не компілювався взагалі. }
  TPackageId = string[PackageIdMax];

{ Чи є Id канонічним ідентифікатором пакета "ім'я-версія-7hex". }
function PackageIdValid(const Id: TPackageId): Boolean;

{ Сегмент імені або версії: непорожній, не з '.', лише [a-z0-9._+-], а з Upper
  ще й [A-Z]. Спільне правило для ID пакета й для ключів картки. }
function PackageSegmentValid(const S: TPackageId; MaxLen: Integer; Upper: Boolean): Boolean;

implementation

function PackageSegmentValid(const S: TPackageId; MaxLen: Integer; Upper: Boolean): Boolean;
var
  I: Integer;
begin
  Result := (S <> '') and (Length(S) <= MaxLen) and (S[1] <> '.');
  for I := 1 to Length(S) do
    if not ((S[I] in ['a'..'z', '0'..'9', '.', '_', '+', '-']) or (Upper and (S[I] in ['A'..'Z']))) then
      Result := False;
end;

function PackageIdValid(const Id: TPackageId): Boolean;
var
  Name, IdPart, VersionPart, Hash: string[PackageIdMax];
  I, Separator: Integer;
begin
  Result := False;
  if (Length(Id) <= 8) or (Length(Id) > PackageIdMax) then
    Exit;
  if Id[Length(Id) - 7] <> '-' then
    Exit;
  Name := Copy(Id, 1, Length(Id) - 8);
  Hash := Copy(Id, Length(Id) - 6, 7);
  { ID має містити непорожні сегменти імені та версії перед 7-hex хешем. }
  Separator := 0;
  for I := 1 to Length(Name) do
    if Name[I] = '-' then
      Separator := I;
  if (Separator <= 1) or (Separator >= Length(Name)) then
    Exit;
  IdPart := Copy(Name, 1, Separator - 1);
  VersionPart := Copy(Name, Separator + 1, Length(Name));
  { Повторюємо ті самі межі й регістр, що SimpleName у CardParse. }
  if not PackageSegmentValid(IdPart, 63, False) or
     not PackageSegmentValid(VersionPart, 31, True) then
    Exit;
  for I := 1 to Length(Hash) do
    if not (Hash[I] in ['0'..'9', 'a'..'f']) then
      Exit;
  Result := True;
end;

end.
