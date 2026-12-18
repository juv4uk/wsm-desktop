{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  Host-читач пакет╕в покол╕ння для в╕кна ╕нсталятора (#1654, #1651).

  Лежить поза графом залежностей ядра, як vy_install_host: ядру ця залежн╕сть в╕д файл╕в не потр╕бна.
  Чита╓ ТЕКУ з system.manifest (так вигляда╓ checkout bazar/ у main або нос╕й) ╕ через
  bazar_source.BazarSourceSurveyDir зводить ╖╖ до зв╕ту для в╕кна. Це ОГЛЯД: зв╕ря╓ манифест,
  index.txt, narinfo ╕ файл передач╕ (FileHash/FileSize), але не розпакову╓ NAR ╕ не зв╕ря╓ NarHash.
  Повну перев╕рку з розпаковкою робить BazarSourceVerify перед розгортанням (воно трива╓ хвилини
  для fpc), тому в╕кно ╖╖ не запуска╓.

  Теку чита╓мо один раз за п╕дключення: в╕кно просить зв╕т при кожн╕й зм╕н╕ доказ╕в.
}
unit vy_install_pkgs_host;

{$mode objfpc}{$H+}

interface

uses
  vy_install_pkgs;

{ П╕дключа╓ читач теки Dir до в╕кна ╕нсталятора. Порожня Dir н╕чого не п╕дключа╓. Тека чита╓ться
  один раз при першому запит╕; зм╕на на диску п╕сля цього не видна до повторного п╕дключення. }
procedure InstallerHostBindPackages(const Dir: TPkgPath);

implementation

uses
  bazar_source, vy_install_app;

var
  CacheDir: TPkgPath = '';
  Done: Boolean = False;
  Cached: TPkgReport;

{ Теку чита╓мо один раз за п╕дключення: в╕кно просить зв╕т при кожн╕й зм╕н╕ доказ╕в. }
procedure ReadCache(out R: TPkgReport);
var
  Generation: Int64;
  Ids: TBazarSurveyIds;
  Sizes: TBazarSurveySizes;
  Err: string;
  I: LongInt;
begin
  if not Done then
  begin
    Done := True;
    PkgClear(Cached);
    if BazarSourceSurveyDir(CacheDir, Generation, Ids, Sizes, Err) then
    begin
      if Length(Ids) > PkgItemMax then
        Cached.Refusal := #$D5' '#$D0#$CF#$CB#$CF#$CC#$A6#$CE#$CE#$D1' '#$DA#$C1#$C2#$C1#$C7#$C1#$D4#$CF' '#$D0#$C1#$CB#$C5#$D4#$A6#$D7''
      else
      begin
        Cached.Available := True;
        Cached.Generation := Generation;
        Cached.Count := Length(Ids);
        for I := 0 to High(Ids) do
        begin
          Cached.Items[I].Id := Ids[I];
          Cached.Items[I].Size := Sizes[I];
        end;
      end;
    end
    else
      Cached.Refusal := Err;
  end;
  R := Cached;
end;

procedure InstallerHostBindPackages(const Dir: TPkgPath);
begin
  if Dir = '' then
    Exit;
  { Повторне п╕дключення чита╓ теку знову. }
  CacheDir := Dir;
  Done := False;
  InstallerAppSetPackageSource(@ReadCache);
end;

finalization
  InstallerAppSetPackageSource(nil);

end.
