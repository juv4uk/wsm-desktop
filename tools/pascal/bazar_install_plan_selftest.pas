{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ План установки (#1652): детермінізм, відмови, згода, порядок фаз. Нічого не відкриває й не пише. }
program bazar_install_plan_selftest;

{$mode fpc}{$modeswitch result}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, bazar_install_plan, bazar_sha256, cwstring, wsm_utf8_locale;

var
  Total, Failed: LongInt;

procedure Check(const Name: string; Condition: Boolean);
begin
  Inc(Total);
  if Condition then
    WriteLn('ok    ', Name)
  else
  begin
    WriteLn('FAIL  ', Name);
    Inc(Failed);
  end;
end;

function Pkg(const Name: string; Seed: Char; Size: Int64): TPlanPackage;
var
  H: string;
begin
  H := Sha256String(Name + Seed);
  Result.Sha256 := H;
  Result.Id := Name + '-' + Copy(H, 1, 7);
  Result.Size := Size;
end;

function Good: TPlanInput;
begin
  Result.TargetPath := '/tmp/wsm-test.img';
  Result.TargetIdentity := 'image-uuid:7f3a0c1e';
  Result.TargetSizeBytes := Int64(20) * 1024 * 1024 * 1024;
  Result.Firmware := 'uefi';
  Result.CpuLevel := 2;
  Result.HwReportConfirmed := True;
  Result.ManifestGeneration := 3;
  Result.ManifestSha256 := Sha256String('manifest');
  Result.PackageCount := 3;
  Result.Packages[0] := Pkg('bazar-0.1.0', 'a', 5000000);
  Result.Packages[1] := Pkg('vyshnia-0.1.0', 'b', 7000000);
  Result.Packages[2] := Pkg('kernel-0.1.0', 'c', 3000000);
end;

function Refused(const In_: TPlanInput; const Needle: string): Boolean;
var
  P: TInstallPlan;
  Err: string;
begin
  Result := (not InstallPlanBuild(In_, P, Err)) and (Err <> '') and (P.Text = '') and
    (P.Digest = '') and (Pos(Needle, Err) > 0);
  if not Result then
    WriteLn('      очікувано "', Needle, '", отримано "', Err, '"');
end;

var
  A, B, X: TPlanInput;
  PA, PB, PC: TInstallPlan;
  Err, Tok, Tok2: string;
  Phase: TPlanPhase;
  I: LongInt;
begin
  Total := 0;
  Failed := 0;

  A := Good;
  Check('план складається', InstallPlanBuild(A, PA, Err) and (Err = ''));
  Check('digest це sha256: + 64 hex', (Copy(PA.Digest, 1, 7) = 'sha256:') and (Length(PA.Digest) = 71));
  Check('digest це SHA-256 канонічного тексту', PA.Digest = 'sha256:' + Sha256String(PA.Text));
  B := Good;
  Check('однакові входи дають байт-ідентичний план',
    InstallPlanBuild(B, PB, Err) and (PA.Text = PB.Text) and (PA.Digest = PB.Digest));
  Check('текст починається з версії формату', Copy(PA.Text, 1, 19) = 'wsm-install-plan=1' + #10);
  Check('завантажувальний запис вказує на kernel-', Pos('boot.kernel=' + A.Packages[2].Id + #10, PA.Text) > 0);
  Check('пакети в порядку розгортання',
    (Pos('package.1=' + A.Packages[0].Id, PA.Text) > 0) and
    (Pos('package.3=' + A.Packages[2].Id, PA.Text) > 0));
  Check('UEFI: перший розділ ef00', Pos('ef00 wsm-esp', PA.Text) > 0);
  B.Firmware := 'bios';
  Check('BIOS: перший розділ ef02', InstallPlanBuild(B, PB, Err) and (Pos('ef02 wsm-bios-boot', PB.Text) > 0));
  Check('інша прошивка дає інший digest', PA.Digest <> PB.Digest);

  { Зміна будь-якого входу міняє digest. }
  B := Good; B.TargetIdentity := 'image-uuid:other';
  Check('інша ідентичність цілі: інший digest', InstallPlanBuild(B, PB, Err) and (PB.Digest <> PA.Digest));
  B := Good; B.CpuLevel := 3;
  Check('інший клас процесора: інший digest', InstallPlanBuild(B, PB, Err) and (PB.Digest <> PA.Digest));
  B := Good; B.ManifestGeneration := 4;
  Check('інше покоління: інший digest', InstallPlanBuild(B, PB, Err) and (PB.Digest <> PA.Digest));
  B := Good; B.Packages[0].Size := B.Packages[0].Size + 1;
  Check('інший розмір пакета: інший digest', InstallPlanBuild(B, PB, Err) and (PB.Digest <> PA.Digest));
  B := Good; X := Good;
  B.Packages[0] := X.Packages[1]; B.Packages[1] := X.Packages[0];
  Check('інший порядок пакетів: інший digest', InstallPlanBuild(B, PB, Err) and (PB.Digest <> PA.Digest));

  { Відмови за ціллю: блоковий пристрій і сумісні форми. }
  B := Good; B.TargetPath := '/dev/nvme0n1';
  Check('NVMe-пристрій відхиляється', Refused(B, 'пристрій'));
  B.TargetPath := '/dev/sda';
  Check('/dev/sda відхиляється', Refused(B, 'пристрій'));
  B.TargetPath := '/DEV/sda';
  Check('регістр шляху не обходить заборону', Refused(B, 'пристрій'));
  B.TargetPath := '\\.\PhysicalDrive0';
  Check('Windows-пристрій відхиляється', Refused(B, 'пристрій'));
  B.TargetPath := 'C:\x\PhysicalDrive1.img';
  Check('PhysicalDrive у шляху відхиляється', Refused(B, 'пристрій'));
  B.TargetPath := '/proc/self/mem';
  Check('/proc відхиляється', Refused(B, 'пристрій'));
  B.TargetPath := '';
  Check('порожня ціль відхиляється', Refused(B, 'не обрано'));
  B.TargetPath := '/tmp/x' + #10 + 'target.kind=device';
  Check('керувальні символи в шляху відхиляються', Refused(B, 'керувальні'));
  B.TargetPath := '/tmp/a/../b.img';
  Check('".." у шляху відхиляється', Refused(B, '..'));
  B.TargetPath := '/tmp/dir/';
  Check('кінцевий роздільник відхиляється', Refused(B, 'кінцевого'));
  B := Good; B.TargetIdentity := '';
  Check('без ідентичності цілі плану нема', Refused(B, 'ідентичність'));
  B.TargetIdentity := 'a' + #10 + 'b';
  Check('керувальні символи в ідентичності відхиляються', Refused(B, 'ідентичність'));
  B.TargetIdentity := StringOfChar('x', 201);
  Check('задовга ідентичність відхиляється', Refused(B, 'ідентичність'));

  { Апаратні факти. }
  B := Good; B.Firmware := '';
  Check('невідома прошивка відхиляється', Refused(B, 'прошивка'));
  B.Firmware := 'UEFI';
  Check('прошивка лише малими літерами', Refused(B, 'прошивка'));
  B := Good; B.HwReportConfirmed := False;
  Check('без апаратного звіту плану нема', Refused(B, 'NOT_VERIFIED'));
  B := Good; B.CpuLevel := 0;
  Check('клас процесора 0 відхиляється', Refused(B, 'клас процесора'));
  B.CpuLevel := 5;
  Check('клас процесора 5 відхиляється', Refused(B, 'клас процесора'));

  { Розмір. }
  B := Good; B.TargetSizeBytes := 0;
  Check('нульовий розмір відхиляється', Refused(B, 'замала'));
  B.TargetSizeBytes := -1;
  Check('від''ємний розмір відхиляється', Refused(B, 'замала'));
  B.TargetSizeBytes := (Int64(12 * 1024) + 513) * 1024 * 1024 - 1;
  Check('на байт менше за мінімум відхиляється', Refused(B, 'замала'));
  B.TargetSizeBytes := (Int64(12 * 1024) + 513) * 1024 * 1024;
  Check('рівно мінімум приймається (UEFI)', InstallPlanBuild(B, PB, Err));
  B.Firmware := 'bios';
  B.TargetSizeBytes := (Int64(12 * 1024) + 2) * 1024 * 1024 - 1;
  Check('BIOS: на байт менше відхиляється', Refused(B, 'замала'));

  { Маніфест і пакети. }
  B := Good; B.ManifestGeneration := 0;
  Check('покоління 0 відхиляється', Refused(B, 'покоління'));
  B := Good; B.ManifestSha256 := 'ABC';
  Check('хибний SHA-256 маніфеста відхиляється', Refused(B, 'маніфеста'));
  B.ManifestSha256 := UpperCase(Sha256String('manifest'));
  Check('великі літери hex відхиляються', Refused(B, 'маніфеста'));
  B := Good; B.PackageCount := 0;
  Check('нуль пакетів відхиляється', Refused(B, 'кількість'));
  B.PackageCount := PlanPackageMax + 1;
  Check('забагато пакетів відхиляється', Refused(B, 'кількість'));
  B := Good; B.Packages[1].Id := '../evil-1.0-0000000';
  Check('ID з обходом каталогів відхиляється', Refused(B, 'ID'));
  B := Good; B.Packages[1].Id := 'x';
  Check('надкороткий ID відхиляється', Refused(B, 'ID'));
  B := Good; B.Packages[1].Sha256 := 'zz';
  Check('хибний SHA-256 пакета відхиляється', Refused(B, 'SHA-256'));
  B := Good; B.Packages[1].Id := 'vyshnia-0.1.0-0000000';
  Check('чужий 7 hex у ID відхиляється', Refused(B, '7 hex'));
  B := Good; B.Packages[1].Size := 0;
  Check('нульовий розмір пакета відхиляється', Refused(B, 'розмір'));
  B.Packages[1].Size := PlanPackageSizeMax + 1;
  Check('завеликий пакет відхиляється', Refused(B, 'розмір'));
  B := Good; B.Packages[1] := B.Packages[0];
  Check('повтор пакета відхиляється', Refused(B, 'повторюється'));
  B := Good; B.PackageCount := 2;
  Check('без kernel- завантажувати нічого', Refused(B, 'kernel-'));
  B := Good; B.PackageCount := 4; B.Packages[3] := Pkg('kernel-0.2.0', 'd', 1000);
  Check('два kernel- неоднозначні', Refused(B, 'кілька'));
  B := Good; B.TargetSizeBytes := (Int64(12 * 1024) + 513) * 1024 * 1024;
  B.Packages[0].Size := PlanPackageSizeMax;
  B.Packages[1].Size := PlanPackageSizeMax;
  B.Packages[2].Size := PlanPackageSizeMax;
  Check('сума пакетів рівно в корінь приймається', InstallPlanBuild(B, PB, Err));
  B.PackageCount := 4;
  B.Packages[3] := Pkg('extra-1.0', 'e', 1);
  Check('пакети більші за корінь відхиляються', Refused(B, 'не вміщуються'));
  B := Good; B.PackageCount := 3;
  for I := 0 to 2 do
    B.Packages[I].Size := 1;
  B.TargetSizeBytes := (Int64(12 * 1024) + 513) * 1024 * 1024;
  Check('мінімальний корінь із дрібними пакетами приймається', InstallPlanBuild(B, PB, Err));

  { Згода. }
  Check('план для згоди складено', InstallPlanBuild(A, PA, Err));
  Tok := InstallPlanConsent(PA, A.TargetIdentity);
  Check('токен це 64 hex', Length(Tok) = 64);
  Check('токен залежить від ідентичності цілі', InstallPlanConsent(PA, 'image-uuid:other') <> Tok);
  Check('згода чинна для тієї ж цілі й плану', InstallPlanConsentValid(PA, A.TargetIdentity, Tok));
  Check('інший токен недійсний', not InstallPlanConsentValid(PA, A.TargetIdentity, StringOfChar('0', 64)));
  Check('порожній токен недійсний', not InstallPlanConsentValid(PA, A.TargetIdentity, ''));
  Check('змінена ідентичність цілі скасовує згоду',
    not InstallPlanConsentValid(PA, 'image-uuid:other', Tok));
  B := Good; B.Packages[0].Size := B.Packages[0].Size + 1;
  InstallPlanBuild(B, PB, Err);
  Check('змінений план скасовує стару згоду (stale consent)',
    not InstallPlanConsentValid(PB, B.TargetIdentity, Tok));
  Tok2 := InstallPlanConsent(PB, B.TargetIdentity);
  Check('новий план має інший токен', (Tok2 <> Tok) and InstallPlanConsentValid(PB, B.TargetIdentity, Tok2));
  Check('токен без ідентичності порожній', InstallPlanConsent(PA, '') = '');
  FillChar(PC, SizeOf(PC), 0);
  Check('токен без плану порожній', InstallPlanConsent(PC, 'x') = '');
  Check('згода за іншою ідентичністю при збігу токена не проходить',
    not InstallPlanConsentValid(PA, 'x', InstallPlanConsent(PA, 'x')));

  { Фази. }
  Phase := ppObserved;
  Check('observe -> consent пропуск відхиляється',
    (not InstallPlanAdvance(Phase, ppConsented, Err)) and (Phase = ppObserved));
  Check('observe -> plan', InstallPlanAdvance(Phase, ppPlanned, Err) and (Phase = ppPlanned));
  Check('plan -> apply пропуск відхиляється',
    (not InstallPlanAdvance(Phase, ppApplied, Err)) and (Phase = ppPlanned));
  Check('plan -> verify до дії відхиляється (постумови лише після дії)',
    (not InstallPlanAdvance(Phase, ppVerified, Err)) and (Phase = ppPlanned));
  Check('plan -> observe назад відхиляється', not InstallPlanAdvance(Phase, ppObserved, Err));
  Check('plan -> plan повтор відхиляється', not InstallPlanAdvance(Phase, ppPlanned, Err));

  { Ворота запису. }
  Check('запис у фазі plan заборонено',
    (not InstallPlanMayApply(PA, ppPlanned, A.TargetIdentity, Tok, PA.Digest, Err)) and (Pos('фазі', Err) > 0));
  Check('запис у фазі observe заборонено',
    not InstallPlanMayApply(PA, ppObserved, A.TargetIdentity, Tok, PA.Digest, Err));
  Check('запис після apply заборонено (повторний запис)',
    not InstallPlanMayApply(PA, ppApplied, A.TargetIdentity, Tok, PA.Digest, Err));
  Check('запис у фазі consented з чинною згодою дозволено',
    InstallPlanMayApply(PA, ppConsented, A.TargetIdentity, Tok, PA.Digest, Err) and (Err = ''));
  Check('показаний інший digest блокує запис',
    (not InstallPlanMayApply(PA, ppConsented, A.TargetIdentity, Tok, PB.Digest, Err)) and (Pos('показаний', Err) > 0));
  Check('змінена ціль блокує запис',
    (not InstallPlanMayApply(PA, ppConsented, 'image-uuid:other', Tok, PA.Digest, Err)) and (Pos('ідентичність', Err) > 0));
  Check('чужий токен блокує запис',
    (not InstallPlanMayApply(PA, ppConsented, A.TargetIdentity, Tok2, PA.Digest, Err)) and (Pos('недійсна', Err) > 0));
  Check('без плану запис заборонено',
    not InstallPlanMayApply(PC, ppConsented, 'x', 'y', '', Err));

  Phase := ppObserved;
  InstallPlanAdvance(Phase, ppPlanned, Err);
  InstallPlanAdvance(Phase, ppConsented, Err);
  Check('повний прохід до згоди', Phase = ppConsented);
  Check('consent -> apply', InstallPlanAdvance(Phase, ppApplied, Err));
  Check('apply -> verify', InstallPlanAdvance(Phase, ppVerified, Err));
  Check('після verify далі нічого',
    (not InstallPlanAdvance(Phase, ppObserved, Err)) and (Phase = ppVerified) and (Err <> ''));

  WriteLn('перевірок: ', Total, ', невдач: ', Failed);
  if Failed <> 0 then
    Halt(1);
  WriteLn('BAZAR_INSTALL_PLAN_SELFTEST_OK');
end.
