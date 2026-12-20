{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ План установки (#1652): детерм╕н╕зм, в╕дмови, згода, порядок фаз. Н╕чого не в╕дкрива╓ й не пише. }
program bazar_install_plan_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

uses
  SysUtils, bazar_install_plan, bazar_sha256;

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
    WriteLn('      оч╕кувано "', Needle, '", отримано "', Err, '"');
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
  Check('план склада╓ться', InstallPlanBuild(A, PA, Err) and (Err = ''));
  Check('digest це sha256: + 64 hex', (Copy(PA.Digest, 1, 7) = 'sha256:') and (Length(PA.Digest) = 71));
  Check('digest це SHA-256 канон╕чного тексту', PA.Digest = 'sha256:' + Sha256String(PA.Text));
  B := Good;
  Check('однаков╕ входи дають байт-╕дентичний план',
    InstallPlanBuild(B, PB, Err) and (PA.Text = PB.Text) and (PA.Digest = PB.Digest));
  Check('текст почина╓ться з верс╕╖ формату', Copy(PA.Text, 1, 19) = 'wsm-install-plan=1' + #10);
  Check('завантажувальний запис вказу╓ на kernel-', Pos('boot.kernel=' + A.Packages[2].Id + #10, PA.Text) > 0);
  Check('пакети в порядку розгортання',
    (Pos('package.1=' + A.Packages[0].Id, PA.Text) > 0) and
    (Pos('package.3=' + A.Packages[2].Id, PA.Text) > 0));
  Check('UEFI: перший розд╕л ef00', Pos('ef00 wsm-esp', PA.Text) > 0);
  B.Firmware := 'bios';
  Check('BIOS: перший розд╕л ef02', InstallPlanBuild(B, PB, Err) and (Pos('ef02 wsm-bios-boot', PB.Text) > 0));
  Check('╕нша прошивка да╓ ╕нший digest', PA.Digest <> PB.Digest);

  { Зм╕на будь-якого входу м╕ня╓ digest. }
  B := Good; B.TargetIdentity := 'image-uuid:other';
  Check('╕нша ╕дентичн╕сть ц╕л╕: ╕нший digest', InstallPlanBuild(B, PB, Err) and (PB.Digest <> PA.Digest));
  B := Good; B.CpuLevel := 3;
  Check('╕нший клас процесора: ╕нший digest', InstallPlanBuild(B, PB, Err) and (PB.Digest <> PA.Digest));
  B := Good; B.ManifestGeneration := 4;
  Check('╕нше покол╕ння: ╕нший digest', InstallPlanBuild(B, PB, Err) and (PB.Digest <> PA.Digest));
  B := Good; B.Packages[0].Size := B.Packages[0].Size + 1;
  Check('╕нший розм╕р пакета: ╕нший digest', InstallPlanBuild(B, PB, Err) and (PB.Digest <> PA.Digest));
  B := Good; X := Good;
  B.Packages[0] := X.Packages[1]; B.Packages[1] := X.Packages[0];
  Check('╕нший порядок пакет╕в: ╕нший digest', InstallPlanBuild(B, PB, Err) and (PB.Digest <> PA.Digest));

  { В╕дмови за ц╕ллю: блоковий пристр╕й ╕ сум╕сн╕ форми. }
  B := Good; B.TargetPath := '/dev/nvme0n1';
  Check('NVMe-пристр╕й в╕дхиля╓ться', Refused(B, 'пристр╕й'));
  B.TargetPath := '/dev/sda';
  Check('/dev/sda в╕дхиля╓ться', Refused(B, 'пристр╕й'));
  B.TargetPath := '/DEV/sda';
  Check('рег╕стр шляху не обходить заборону', Refused(B, 'пристр╕й'));
  B.TargetPath := '\\.\PhysicalDrive0';
  Check('Windows-пристр╕й в╕дхиля╓ться', Refused(B, 'пристр╕й'));
  B.TargetPath := 'C:\x\PhysicalDrive1.img';
  Check('PhysicalDrive у шляху в╕дхиля╓ться', Refused(B, 'пристр╕й'));
  B.TargetPath := '/proc/self/mem';
  Check('/proc в╕дхиля╓ться', Refused(B, 'пристр╕й'));
  B.TargetPath := '';
  Check('порожня ц╕ль в╕дхиля╓ться', Refused(B, 'не обрано'));
  B.TargetPath := '/tmp/x' + #10 + 'target.kind=device';
  Check('керувальн╕ символи в шляху в╕дхиляються', Refused(B, 'керувальн╕'));
  B.TargetPath := '/tmp/a/../b.img';
  Check('".." у шляху в╕дхиля╓ться', Refused(B, '..'));
  B.TargetPath := '/tmp/dir/';
  Check('к╕нцевий розд╕льник в╕дхиля╓ться', Refused(B, 'к╕нцевого'));
  B := Good; B.TargetIdentity := '';
  Check('без ╕дентичност╕ ц╕л╕ плану нема', Refused(B, '╕дентичн╕сть'));
  B.TargetIdentity := 'a' + #10 + 'b';
  Check('керувальн╕ символи в ╕дентичност╕ в╕дхиляються', Refused(B, '╕дентичн╕сть'));
  B.TargetIdentity := StringOfChar('x', 201);
  Check('задовга ╕дентичн╕сть в╕дхиля╓ться', Refused(B, '╕дентичн╕сть'));

  { Апаратн╕ факти. }
  B := Good; B.Firmware := '';
  Check('нев╕дома прошивка в╕дхиля╓ться', Refused(B, 'прошивка'));
  B.Firmware := 'UEFI';
  Check('прошивка лише малими л╕терами', Refused(B, 'прошивка'));
  B := Good; B.HwReportConfirmed := False;
  Check('без апаратного зв╕ту плану нема', Refused(B, 'NOT_VERIFIED'));
  B := Good; B.CpuLevel := 0;
  Check('клас процесора 0 в╕дхиля╓ться', Refused(B, 'клас процесора'));
  B.CpuLevel := 5;
  Check('клас процесора 5 в╕дхиля╓ться', Refused(B, 'клас процесора'));

  { Розм╕р. }
  B := Good; B.TargetSizeBytes := 0;
  Check('нульовий розм╕р в╕дхиля╓ться', Refused(B, 'замала'));
  B.TargetSizeBytes := -1;
  Check('в╕д''╓мний розм╕р в╕дхиля╓ться', Refused(B, 'замала'));
  B.TargetSizeBytes := (Int64(12 * 1024) + 513) * 1024 * 1024 - 1;
  Check('на байт менше за м╕н╕мум в╕дхиля╓ться', Refused(B, 'замала'));
  B.TargetSizeBytes := (Int64(12 * 1024) + 513) * 1024 * 1024;
  Check('р╕вно м╕н╕мум прийма╓ться (UEFI)', InstallPlanBuild(B, PB, Err));
  B.Firmware := 'bios';
  B.TargetSizeBytes := (Int64(12 * 1024) + 2) * 1024 * 1024 - 1;
  Check('BIOS: на байт менше в╕дхиля╓ться', Refused(B, 'замала'));

  { Ман╕фест ╕ пакети. }
  B := Good; B.ManifestGeneration := 0;
  Check('покол╕ння 0 в╕дхиля╓ться', Refused(B, 'покол╕ння'));
  B := Good; B.ManifestSha256 := 'ABC';
  Check('хибний SHA-256 ман╕феста в╕дхиля╓ться', Refused(B, 'ман╕феста'));
  B.ManifestSha256 := UpperCase(Sha256String('manifest'));
  Check('велик╕ л╕тери hex в╕дхиляються', Refused(B, 'ман╕феста'));
  B := Good; B.PackageCount := 0;
  Check('нуль пакет╕в в╕дхиля╓ться', Refused(B, 'к╕льк╕сть'));
  B.PackageCount := PlanPackageMax + 1;
  Check('забагато пакет╕в в╕дхиля╓ться', Refused(B, 'к╕льк╕сть'));
  B := Good; B.Packages[1].Id := '../evil-1.0-0000000';
  Check('ID з обходом каталог╕в в╕дхиля╓ться', Refused(B, 'ID'));
  B := Good; B.Packages[1].Id := 'x';
  Check('надкороткий ID в╕дхиля╓ться', Refused(B, 'ID'));
  B := Good; B.Packages[1].Sha256 := 'zz';
  Check('хибний SHA-256 пакета в╕дхиля╓ться', Refused(B, 'SHA-256'));
  B := Good; B.Packages[1].Id := 'vyshnia-0.1.0-0000000';
  Check('чужий 7 hex у ID в╕дхиля╓ться', Refused(B, '7 hex'));
  B := Good; B.Packages[1].Size := 0;
  Check('нульовий розм╕р пакета в╕дхиля╓ться', Refused(B, 'розм╕р'));
  B.Packages[1].Size := PlanPackageSizeMax + 1;
  Check('завеликий пакет в╕дхиля╓ться', Refused(B, 'розм╕р'));
  B := Good; B.Packages[1] := B.Packages[0];
  Check('повтор пакета в╕дхиля╓ться', Refused(B, 'повторю╓ться'));
  B := Good; B.PackageCount := 2;
  Check('без kernel- завантажувати н╕чого', Refused(B, 'kernel-'));
  B := Good; B.PackageCount := 4; B.Packages[3] := Pkg('kernel-0.2.0', 'd', 1000);
  Check('два kernel- неоднозначн╕', Refused(B, 'к╕лька'));
  B := Good; B.TargetSizeBytes := (Int64(12 * 1024) + 513) * 1024 * 1024;
  B.Packages[0].Size := PlanPackageSizeMax;
  B.Packages[1].Size := PlanPackageSizeMax;
  B.Packages[2].Size := PlanPackageSizeMax;
  Check('сума пакет╕в р╕вно в кор╕нь прийма╓ться', InstallPlanBuild(B, PB, Err));
  B.PackageCount := 4;
  B.Packages[3] := Pkg('extra-1.0', 'e', 1);
  Check('пакети б╕льш╕ за кор╕нь в╕дхиляються', Refused(B, 'не вм╕щуються'));
  B := Good; B.PackageCount := 3;
  for I := 0 to 2 do
    B.Packages[I].Size := 1;
  B.TargetSizeBytes := (Int64(12 * 1024) + 513) * 1024 * 1024;
  Check('м╕н╕мальний кор╕нь ╕з др╕бними пакетами прийма╓ться', InstallPlanBuild(B, PB, Err));

  { Згода. }
  Check('план для згоди складено', InstallPlanBuild(A, PA, Err));
  Tok := InstallPlanConsent(PA, A.TargetIdentity);
  Check('токен це 64 hex', Length(Tok) = 64);
  Check('токен залежить в╕д ╕дентичност╕ ц╕л╕', InstallPlanConsent(PA, 'image-uuid:other') <> Tok);
  Check('згода чинна для т╕╓╖ ж ц╕л╕ й плану', InstallPlanConsentValid(PA, A.TargetIdentity, Tok));
  Check('╕нший токен нед╕йсний', not InstallPlanConsentValid(PA, A.TargetIdentity, StringOfChar('0', 64)));
  Check('порожн╕й токен нед╕йсний', not InstallPlanConsentValid(PA, A.TargetIdentity, ''));
  Check('зм╕нена ╕дентичн╕сть ц╕л╕ скасову╓ згоду',
    not InstallPlanConsentValid(PA, 'image-uuid:other', Tok));
  B := Good; B.Packages[0].Size := B.Packages[0].Size + 1;
  InstallPlanBuild(B, PB, Err);
  Check('зм╕нений план скасову╓ стару згоду (stale consent)',
    not InstallPlanConsentValid(PB, B.TargetIdentity, Tok));
  Tok2 := InstallPlanConsent(PB, B.TargetIdentity);
  Check('новий план ма╓ ╕нший токен', (Tok2 <> Tok) and InstallPlanConsentValid(PB, B.TargetIdentity, Tok2));
  Check('токен без ╕дентичност╕ порожн╕й', InstallPlanConsent(PA, '') = '');
  FillChar(PC, SizeOf(PC), 0);
  Check('токен без плану порожн╕й', InstallPlanConsent(PC, 'x') = '');
  Check('згода за ╕ншою ╕дентичн╕стю при зб╕гу токена не проходить',
    not InstallPlanConsentValid(PA, 'x', InstallPlanConsent(PA, 'x')));

  { Фази. }
  Phase := ppObserved;
  Check('observe -> consent пропуск в╕дхиля╓ться',
    (not InstallPlanAdvance(Phase, ppConsented, Err)) and (Phase = ppObserved));
  Check('observe -> plan', InstallPlanAdvance(Phase, ppPlanned, Err) and (Phase = ppPlanned));
  Check('plan -> apply пропуск в╕дхиля╓ться',
    (not InstallPlanAdvance(Phase, ppApplied, Err)) and (Phase = ppPlanned));
  Check('plan -> verify до д╕╖ в╕дхиля╓ться (постумови лише п╕сля д╕╖)',
    (not InstallPlanAdvance(Phase, ppVerified, Err)) and (Phase = ppPlanned));
  Check('plan -> observe назад в╕дхиля╓ться', not InstallPlanAdvance(Phase, ppObserved, Err));
  Check('plan -> plan повтор в╕дхиля╓ться', not InstallPlanAdvance(Phase, ppPlanned, Err));

  { Ворота запису. }
  Check('запис у фаз╕ plan заборонено',
    (not InstallPlanMayApply(PA, ppPlanned, A.TargetIdentity, Tok, PA.Digest, Err)) and (Pos('фаз╕', Err) > 0));
  Check('запис у фаз╕ observe заборонено',
    not InstallPlanMayApply(PA, ppObserved, A.TargetIdentity, Tok, PA.Digest, Err));
  Check('запис п╕сля apply заборонено (повторний запис)',
    not InstallPlanMayApply(PA, ppApplied, A.TargetIdentity, Tok, PA.Digest, Err));
  Check('запис у фаз╕ consented з чинною згодою дозволено',
    InstallPlanMayApply(PA, ppConsented, A.TargetIdentity, Tok, PA.Digest, Err) and (Err = ''));
  Check('показаний ╕нший digest блоку╓ запис',
    (not InstallPlanMayApply(PA, ppConsented, A.TargetIdentity, Tok, PB.Digest, Err)) and (Pos('показаний', Err) > 0));
  Check('зм╕нена ц╕ль блоку╓ запис',
    (not InstallPlanMayApply(PA, ppConsented, 'image-uuid:other', Tok, PA.Digest, Err)) and (Pos('╕дентичн╕сть', Err) > 0));
  Check('чужий токен блоку╓ запис',
    (not InstallPlanMayApply(PA, ppConsented, A.TargetIdentity, Tok2, PA.Digest, Err)) and (Pos('нед╕йсна', Err) > 0));
  Check('без плану запис заборонено',
    not InstallPlanMayApply(PC, ppConsented, 'x', 'y', '', Err));

  Phase := ppObserved;
  InstallPlanAdvance(Phase, ppPlanned, Err);
  InstallPlanAdvance(Phase, ppConsented, Err);
  Check('повний прох╕д до згоди', Phase = ppConsented);
  Check('consent -> apply', InstallPlanAdvance(Phase, ppApplied, Err));
  Check('apply -> verify', InstallPlanAdvance(Phase, ppVerified, Err));
  Check('п╕сля verify дал╕ н╕чого',
    (not InstallPlanAdvance(Phase, ppObserved, Err)) and (Phase = ppVerified) and (Err <> ''));

  WriteLn('перев╕рок: ', Total, ', невдач: ', Failed);
  if Failed <> 0 then
    Halt(1);
  WriteLn('BAZAR_INSTALL_PLAN_SELFTEST_OK');
end.
