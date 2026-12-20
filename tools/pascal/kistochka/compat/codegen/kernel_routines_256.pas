{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  256 підпрограм із тілами - рівно межа KISTOCHKA_MAX_ROUTINES.

  Двопрохідна реєстрація (#2444) заводить заголовки в першому проході, а
  другий прохід заповнює ті самі слоти. Перевірка межі стояла на вході й
  відхиляла вже наявний слот як ceTooLarge, тож юніт із рівно 256
  підпрограмами не збирався взагалі.
}
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program kernel_routines_256;

var
  Total: LongInt;

procedure P000;
begin
  Total := Total + 1;
end;

procedure P001;
begin
  Total := Total + 1;
end;

procedure P002;
begin
  Total := Total + 1;
end;

procedure P003;
begin
  Total := Total + 1;
end;

procedure P004;
begin
  Total := Total + 1;
end;

procedure P005;
begin
  Total := Total + 1;
end;

procedure P006;
begin
  Total := Total + 1;
end;

procedure P007;
begin
  Total := Total + 1;
end;

procedure P008;
begin
  Total := Total + 1;
end;

procedure P009;
begin
  Total := Total + 1;
end;

procedure P010;
begin
  Total := Total + 1;
end;

procedure P011;
begin
  Total := Total + 1;
end;

procedure P012;
begin
  Total := Total + 1;
end;

procedure P013;
begin
  Total := Total + 1;
end;

procedure P014;
begin
  Total := Total + 1;
end;

procedure P015;
begin
  Total := Total + 1;
end;

procedure P016;
begin
  Total := Total + 1;
end;

procedure P017;
begin
  Total := Total + 1;
end;

procedure P018;
begin
  Total := Total + 1;
end;

procedure P019;
begin
  Total := Total + 1;
end;

procedure P020;
begin
  Total := Total + 1;
end;

procedure P021;
begin
  Total := Total + 1;
end;

procedure P022;
begin
  Total := Total + 1;
end;

procedure P023;
begin
  Total := Total + 1;
end;

procedure P024;
begin
  Total := Total + 1;
end;

procedure P025;
begin
  Total := Total + 1;
end;

procedure P026;
begin
  Total := Total + 1;
end;

procedure P027;
begin
  Total := Total + 1;
end;

procedure P028;
begin
  Total := Total + 1;
end;

procedure P029;
begin
  Total := Total + 1;
end;

procedure P030;
begin
  Total := Total + 1;
end;

procedure P031;
begin
  Total := Total + 1;
end;

procedure P032;
begin
  Total := Total + 1;
end;

procedure P033;
begin
  Total := Total + 1;
end;

procedure P034;
begin
  Total := Total + 1;
end;

procedure P035;
begin
  Total := Total + 1;
end;

procedure P036;
begin
  Total := Total + 1;
end;

procedure P037;
begin
  Total := Total + 1;
end;

procedure P038;
begin
  Total := Total + 1;
end;

procedure P039;
begin
  Total := Total + 1;
end;

procedure P040;
begin
  Total := Total + 1;
end;

procedure P041;
begin
  Total := Total + 1;
end;

procedure P042;
begin
  Total := Total + 1;
end;

procedure P043;
begin
  Total := Total + 1;
end;

procedure P044;
begin
  Total := Total + 1;
end;

procedure P045;
begin
  Total := Total + 1;
end;

procedure P046;
begin
  Total := Total + 1;
end;

procedure P047;
begin
  Total := Total + 1;
end;

procedure P048;
begin
  Total := Total + 1;
end;

procedure P049;
begin
  Total := Total + 1;
end;

procedure P050;
begin
  Total := Total + 1;
end;

procedure P051;
begin
  Total := Total + 1;
end;

procedure P052;
begin
  Total := Total + 1;
end;

procedure P053;
begin
  Total := Total + 1;
end;

procedure P054;
begin
  Total := Total + 1;
end;

procedure P055;
begin
  Total := Total + 1;
end;

procedure P056;
begin
  Total := Total + 1;
end;

procedure P057;
begin
  Total := Total + 1;
end;

procedure P058;
begin
  Total := Total + 1;
end;

procedure P059;
begin
  Total := Total + 1;
end;

procedure P060;
begin
  Total := Total + 1;
end;

procedure P061;
begin
  Total := Total + 1;
end;

procedure P062;
begin
  Total := Total + 1;
end;

procedure P063;
begin
  Total := Total + 1;
end;

procedure P064;
begin
  Total := Total + 1;
end;

procedure P065;
begin
  Total := Total + 1;
end;

procedure P066;
begin
  Total := Total + 1;
end;

procedure P067;
begin
  Total := Total + 1;
end;

procedure P068;
begin
  Total := Total + 1;
end;

procedure P069;
begin
  Total := Total + 1;
end;

procedure P070;
begin
  Total := Total + 1;
end;

procedure P071;
begin
  Total := Total + 1;
end;

procedure P072;
begin
  Total := Total + 1;
end;

procedure P073;
begin
  Total := Total + 1;
end;

procedure P074;
begin
  Total := Total + 1;
end;

procedure P075;
begin
  Total := Total + 1;
end;

procedure P076;
begin
  Total := Total + 1;
end;

procedure P077;
begin
  Total := Total + 1;
end;

procedure P078;
begin
  Total := Total + 1;
end;

procedure P079;
begin
  Total := Total + 1;
end;

procedure P080;
begin
  Total := Total + 1;
end;

procedure P081;
begin
  Total := Total + 1;
end;

procedure P082;
begin
  Total := Total + 1;
end;

procedure P083;
begin
  Total := Total + 1;
end;

procedure P084;
begin
  Total := Total + 1;
end;

procedure P085;
begin
  Total := Total + 1;
end;

procedure P086;
begin
  Total := Total + 1;
end;

procedure P087;
begin
  Total := Total + 1;
end;

procedure P088;
begin
  Total := Total + 1;
end;

procedure P089;
begin
  Total := Total + 1;
end;

procedure P090;
begin
  Total := Total + 1;
end;

procedure P091;
begin
  Total := Total + 1;
end;

procedure P092;
begin
  Total := Total + 1;
end;

procedure P093;
begin
  Total := Total + 1;
end;

procedure P094;
begin
  Total := Total + 1;
end;

procedure P095;
begin
  Total := Total + 1;
end;

procedure P096;
begin
  Total := Total + 1;
end;

procedure P097;
begin
  Total := Total + 1;
end;

procedure P098;
begin
  Total := Total + 1;
end;

procedure P099;
begin
  Total := Total + 1;
end;

procedure P100;
begin
  Total := Total + 1;
end;

procedure P101;
begin
  Total := Total + 1;
end;

procedure P102;
begin
  Total := Total + 1;
end;

procedure P103;
begin
  Total := Total + 1;
end;

procedure P104;
begin
  Total := Total + 1;
end;

procedure P105;
begin
  Total := Total + 1;
end;

procedure P106;
begin
  Total := Total + 1;
end;

procedure P107;
begin
  Total := Total + 1;
end;

procedure P108;
begin
  Total := Total + 1;
end;

procedure P109;
begin
  Total := Total + 1;
end;

procedure P110;
begin
  Total := Total + 1;
end;

procedure P111;
begin
  Total := Total + 1;
end;

procedure P112;
begin
  Total := Total + 1;
end;

procedure P113;
begin
  Total := Total + 1;
end;

procedure P114;
begin
  Total := Total + 1;
end;

procedure P115;
begin
  Total := Total + 1;
end;

procedure P116;
begin
  Total := Total + 1;
end;

procedure P117;
begin
  Total := Total + 1;
end;

procedure P118;
begin
  Total := Total + 1;
end;

procedure P119;
begin
  Total := Total + 1;
end;

procedure P120;
begin
  Total := Total + 1;
end;

procedure P121;
begin
  Total := Total + 1;
end;

procedure P122;
begin
  Total := Total + 1;
end;

procedure P123;
begin
  Total := Total + 1;
end;

procedure P124;
begin
  Total := Total + 1;
end;

procedure P125;
begin
  Total := Total + 1;
end;

procedure P126;
begin
  Total := Total + 1;
end;

procedure P127;
begin
  Total := Total + 1;
end;

procedure P128;
begin
  Total := Total + 1;
end;

procedure P129;
begin
  Total := Total + 1;
end;

procedure P130;
begin
  Total := Total + 1;
end;

procedure P131;
begin
  Total := Total + 1;
end;

procedure P132;
begin
  Total := Total + 1;
end;

procedure P133;
begin
  Total := Total + 1;
end;

procedure P134;
begin
  Total := Total + 1;
end;

procedure P135;
begin
  Total := Total + 1;
end;

procedure P136;
begin
  Total := Total + 1;
end;

procedure P137;
begin
  Total := Total + 1;
end;

procedure P138;
begin
  Total := Total + 1;
end;

procedure P139;
begin
  Total := Total + 1;
end;

procedure P140;
begin
  Total := Total + 1;
end;

procedure P141;
begin
  Total := Total + 1;
end;

procedure P142;
begin
  Total := Total + 1;
end;

procedure P143;
begin
  Total := Total + 1;
end;

procedure P144;
begin
  Total := Total + 1;
end;

procedure P145;
begin
  Total := Total + 1;
end;

procedure P146;
begin
  Total := Total + 1;
end;

procedure P147;
begin
  Total := Total + 1;
end;

procedure P148;
begin
  Total := Total + 1;
end;

procedure P149;
begin
  Total := Total + 1;
end;

procedure P150;
begin
  Total := Total + 1;
end;

procedure P151;
begin
  Total := Total + 1;
end;

procedure P152;
begin
  Total := Total + 1;
end;

procedure P153;
begin
  Total := Total + 1;
end;

procedure P154;
begin
  Total := Total + 1;
end;

procedure P155;
begin
  Total := Total + 1;
end;

procedure P156;
begin
  Total := Total + 1;
end;

procedure P157;
begin
  Total := Total + 1;
end;

procedure P158;
begin
  Total := Total + 1;
end;

procedure P159;
begin
  Total := Total + 1;
end;

procedure P160;
begin
  Total := Total + 1;
end;

procedure P161;
begin
  Total := Total + 1;
end;

procedure P162;
begin
  Total := Total + 1;
end;

procedure P163;
begin
  Total := Total + 1;
end;

procedure P164;
begin
  Total := Total + 1;
end;

procedure P165;
begin
  Total := Total + 1;
end;

procedure P166;
begin
  Total := Total + 1;
end;

procedure P167;
begin
  Total := Total + 1;
end;

procedure P168;
begin
  Total := Total + 1;
end;

procedure P169;
begin
  Total := Total + 1;
end;

procedure P170;
begin
  Total := Total + 1;
end;

procedure P171;
begin
  Total := Total + 1;
end;

procedure P172;
begin
  Total := Total + 1;
end;

procedure P173;
begin
  Total := Total + 1;
end;

procedure P174;
begin
  Total := Total + 1;
end;

procedure P175;
begin
  Total := Total + 1;
end;

procedure P176;
begin
  Total := Total + 1;
end;

procedure P177;
begin
  Total := Total + 1;
end;

procedure P178;
begin
  Total := Total + 1;
end;

procedure P179;
begin
  Total := Total + 1;
end;

procedure P180;
begin
  Total := Total + 1;
end;

procedure P181;
begin
  Total := Total + 1;
end;

procedure P182;
begin
  Total := Total + 1;
end;

procedure P183;
begin
  Total := Total + 1;
end;

procedure P184;
begin
  Total := Total + 1;
end;

procedure P185;
begin
  Total := Total + 1;
end;

procedure P186;
begin
  Total := Total + 1;
end;

procedure P187;
begin
  Total := Total + 1;
end;

procedure P188;
begin
  Total := Total + 1;
end;

procedure P189;
begin
  Total := Total + 1;
end;

procedure P190;
begin
  Total := Total + 1;
end;

procedure P191;
begin
  Total := Total + 1;
end;

procedure P192;
begin
  Total := Total + 1;
end;

procedure P193;
begin
  Total := Total + 1;
end;

procedure P194;
begin
  Total := Total + 1;
end;

procedure P195;
begin
  Total := Total + 1;
end;

procedure P196;
begin
  Total := Total + 1;
end;

procedure P197;
begin
  Total := Total + 1;
end;

procedure P198;
begin
  Total := Total + 1;
end;

procedure P199;
begin
  Total := Total + 1;
end;

procedure P200;
begin
  Total := Total + 1;
end;

procedure P201;
begin
  Total := Total + 1;
end;

procedure P202;
begin
  Total := Total + 1;
end;

procedure P203;
begin
  Total := Total + 1;
end;

procedure P204;
begin
  Total := Total + 1;
end;

procedure P205;
begin
  Total := Total + 1;
end;

procedure P206;
begin
  Total := Total + 1;
end;

procedure P207;
begin
  Total := Total + 1;
end;

procedure P208;
begin
  Total := Total + 1;
end;

procedure P209;
begin
  Total := Total + 1;
end;

procedure P210;
begin
  Total := Total + 1;
end;

procedure P211;
begin
  Total := Total + 1;
end;

procedure P212;
begin
  Total := Total + 1;
end;

procedure P213;
begin
  Total := Total + 1;
end;

procedure P214;
begin
  Total := Total + 1;
end;

procedure P215;
begin
  Total := Total + 1;
end;

procedure P216;
begin
  Total := Total + 1;
end;

procedure P217;
begin
  Total := Total + 1;
end;

procedure P218;
begin
  Total := Total + 1;
end;

procedure P219;
begin
  Total := Total + 1;
end;

procedure P220;
begin
  Total := Total + 1;
end;

procedure P221;
begin
  Total := Total + 1;
end;

procedure P222;
begin
  Total := Total + 1;
end;

procedure P223;
begin
  Total := Total + 1;
end;

procedure P224;
begin
  Total := Total + 1;
end;

procedure P225;
begin
  Total := Total + 1;
end;

procedure P226;
begin
  Total := Total + 1;
end;

procedure P227;
begin
  Total := Total + 1;
end;

procedure P228;
begin
  Total := Total + 1;
end;

procedure P229;
begin
  Total := Total + 1;
end;

procedure P230;
begin
  Total := Total + 1;
end;

procedure P231;
begin
  Total := Total + 1;
end;

procedure P232;
begin
  Total := Total + 1;
end;

procedure P233;
begin
  Total := Total + 1;
end;

procedure P234;
begin
  Total := Total + 1;
end;

procedure P235;
begin
  Total := Total + 1;
end;

procedure P236;
begin
  Total := Total + 1;
end;

procedure P237;
begin
  Total := Total + 1;
end;

procedure P238;
begin
  Total := Total + 1;
end;

procedure P239;
begin
  Total := Total + 1;
end;

procedure P240;
begin
  Total := Total + 1;
end;

procedure P241;
begin
  Total := Total + 1;
end;

procedure P242;
begin
  Total := Total + 1;
end;

procedure P243;
begin
  Total := Total + 1;
end;

procedure P244;
begin
  Total := Total + 1;
end;

procedure P245;
begin
  Total := Total + 1;
end;

procedure P246;
begin
  Total := Total + 1;
end;

procedure P247;
begin
  Total := Total + 1;
end;

procedure P248;
begin
  Total := Total + 1;
end;

procedure P249;
begin
  Total := Total + 1;
end;

procedure P250;
begin
  Total := Total + 1;
end;

procedure P251;
begin
  Total := Total + 1;
end;

procedure P252;
begin
  Total := Total + 1;
end;

procedure P253;
begin
  Total := Total + 1;
end;

procedure P254;
begin
  Total := Total + 1;
end;

procedure P255;
begin
  Total := Total + 1;
end;

begin
  Total := 0;
  P000;
  P255;
  if Total <> 2 then
    Halt(1);
  Halt(0);
end.
