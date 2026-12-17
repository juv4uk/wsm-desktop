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

  Теку читаємо один раз при першому запиті: вікно просить звіт при кожній зміні доказів.
}
unit vy_install_pkgs_host;

{$mode objfpc}{$H+}

interface

{ Підключає читач теки Dir до вікна інсталятора. Порожня Dir нічого не підключає. Тека читається
  один раз при першому запиті; зміна на диску після цього не видна до повторного підключення. }
procedure InstallerHostBindPackages(const Dir: string);

implementation

uses
  bazar_source, vy_install_pkgs, vy_install_app;

type
  TCachePkgProvider = class(TPkgProvider)
  private
    FDir: string;
    FDone: Boolean;
    FReport: TPkgReport;
  public
    constructor Create(const ADir: string);
    function Report: TPkgReport; override;
  end;

var
  Provider: TCachePkgProvider = nil;

constructor TCachePkgProvider.Create(const ADir: string);
begin
  inherited Create;
  FDir := ADir;
end;

function TCachePkgProvider.Report: TPkgReport;
var
  Generation: Int64;
  Ids: TBazarSurveyIds;
  Sizes: TBazarSurveySizes;
  Err: string;
  I: LongInt;
begin
  if not FDone then
  begin
    FDone := True;
    PkgClear(FReport);
    if BazarSourceSurveyDir(FDir, Generation, Ids, Sizes, Err) then
    begin
      FReport.Available := True;
      FReport.Generation := Generation;
      SetLength(FReport.Items, Length(Ids));
      for I := 0 to High(Ids) do
      begin
        FReport.Items[I].Id := Ids[I];
        FReport.Items[I].Size := Sizes[I];
      end;
    end
    else
      FReport.Refusal := Err;
  end;
  Result := FReport;
end;

procedure InstallerHostBindPackages(const Dir: string);
begin
  if Dir = '' then
    Exit;
  { Повторне підключення замінює читач: новий читач прочитає теку знову. }
  InstallerAppSetPackageProvider(nil);
  Provider.Free;
  Provider := TCachePkgProvider.Create(Dir);
  InstallerAppSetPackageProvider(Provider);
end;

finalization
  InstallerAppSetPackageProvider(nil);
  Provider.Free;

end.
