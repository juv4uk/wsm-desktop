{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{
  vy_package_id: граматика ╕дентиф╕катора пакета - чиста перев╕рка рядка.

  ╤дентиф╕катор пакета ма╓ вигляд "╕м'я-верс╕я-7hex": ╕м'я (до 63 символ╕в,
  мал╕ л╕тери), верс╕я (до 31 символу, велик╕ теж дозволен╕) ╕ р╕вно 7 малих
  hex-символ╕в хешу, розд╕лен╕ деф╕сами. Той самий ID, що в картц╕ пакета
  (card=1/2) ╕ в тец╕ /bazar, тому граматика мусить бути одна на вс╕х.

  Юн╕т навмисно без жодного uses ╕ без тип╕в картки: це правило системи, а не
  частина ╕нтерфейсу картки. Його беруть ╕ ui/src/vy_card.pas (картка пакета),
  ╕ tools/pascal (ман╕фест, менеджер, залежност╕), щоб н╕хто не тягнув TCard
  ╕ розб╕р картки заради перев╕рки одного рядка.
}
{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}
unit vy_package_id;

interface

const
  { ╕м'я (63) + '-' + верс╕я (31) + '-' + 7-hex хеш ╕ розд╕льники. }
  PackageIdMax = 63 + 1 + 31 + 1 + 7;

type
  { ╤менований тип, а не голий string[N]: FPC в╕дмовля╓
    "Parameters or result types cannot contain local type", коли
    обмежений рядок сто╖ть безпосередньо в параметр╕ чи результат╕.
    Без цього юн╕т не комп╕лювався взагал╕. }
  TPackageId = string[PackageIdMax];

{ Чи ╓ Id канон╕чним ╕дентиф╕катором пакета "╕м'я-верс╕я-7hex". }
function PackageIdValid(const Id: TPackageId): Boolean;

{ Сегмент ╕мен╕ або верс╕╖: непорожн╕й, не з '.', лише [a-z0-9._+-], а з Upper
  ще й [A-Z]. Сп╕льне правило для ID пакета й для ключ╕в картки. }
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
  { ID ма╓ м╕стити непорожн╕ сегменти ╕мен╕ та верс╕╖ перед 7-hex хешем. }
  Separator := 0;
  for I := 1 to Length(Name) do
    if Name[I] = '-' then
      Separator := I;
  if (Separator <= 1) or (Separator >= Length(Name)) then
    Exit;
  IdPart := Copy(Name, 1, Separator - 1);
  VersionPart := Copy(Name, Separator + 1, Length(Name));
  { Повторю╓мо т╕ сам╕ меж╕ й рег╕стр, що SimpleName у CardParse. }
  if not PackageSegmentValid(IdPart, 63, False) or
     not PackageSegmentValid(VersionPart, 31, True) then
    Exit;
  for I := 1 to Length(Hash) do
    if not (Hash[I] in ['0'..'9', 'a'..'f']) then
      Exit;
  Result := True;
end;

end.
