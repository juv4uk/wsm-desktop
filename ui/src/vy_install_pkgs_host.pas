{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  Host-читач пакетів покоління для вікна інсталятора (#1654, #1651).

  Лежить поза графом залежностей ядра, як vy_install_host: ядру ця залежність від файлів не потрібна.
  Читає ТЕКУ з system.manifest (так виглядає checkout bazar/ у main або носій) і через
  bazar_source.BazarSourceSurveyDir зводить її до звіту для вікна. Це ОГЛЯД: звіряє манифест,
  index.txt, narinfo і файл передачі (FileHash/FileSize), але не розпаковує NAR і не звіряє NarHash.
  Повну перевірку з розпаковкою робить BazarSourceVerify перед розгортанням (воно триває хвилини
  для fpc), тому вікно її не запускає.

  Теку читаємо один раз за підключення: вікно просить звіт при кожній зміні доказів.
}
unit vy_install_pkgs_host;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}

interface

uses
  vy_install_pkgs;

{ Підключає читач теки Dir до вікна інсталятора. Порожня Dir нічого не підключає. Тека читається
  один раз при першому запиті; зміна на диску після цього не видна до повторного підключення. }
procedure InstallerHostBindPackages(const Dir: TPkgPath);

implementation

uses
  bazar_source, vy_install_app;

var
  CacheDir: TPkgPath = '';
  Done: Boolean = False;
  Cached: TPkgReport;

{ Теку читаємо один раз за підключення: вікно просить звіт при кожній зміні доказів. }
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
        Cached.Refusal := 'у покоління забагато пакетів'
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
  { Повторне підключення читає теку знову. }
  CacheDir := Dir;
  Done := False;
  InstallerAppSetPackageSource(@ReadCache);
end;

finalization
  InstallerAppSetPackageSource(nil);

end.
