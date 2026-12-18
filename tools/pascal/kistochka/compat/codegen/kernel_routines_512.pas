{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  512 підпрограм із тілами — рівно межа KISTOCHKA_MAX_ROUTINES.

  Межа піднята з 256 (#2478): самозбір драйвера Кісточки потребує
  щонайменше 265 підпрограм в одному образі (дев'ять модулів разом),
  тож 256 відхиляло kistochka_codegen.pas — найбільший модуль
  компілятора — ще до самозбірки. 512 — подвійний запас на програми
  самоперевірки й наступні модулі. Таблиця Routines статична: 216 Б
  на запис (виміряно — .bss виріс на 55296 Б при +256 записах), тобто
  512 записів коштують близько 108 КБ .bss.
}
{$mode objfpc}{$H-}
program kernel_routines_512;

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

procedure P256;
begin
  Total := Total + 1;
end;

procedure P257;
begin
  Total := Total + 1;
end;

procedure P258;
begin
  Total := Total + 1;
end;

procedure P259;
begin
  Total := Total + 1;
end;

procedure P260;
begin
  Total := Total + 1;
end;

procedure P261;
begin
  Total := Total + 1;
end;

procedure P262;
begin
  Total := Total + 1;
end;

procedure P263;
begin
  Total := Total + 1;
end;

procedure P264;
begin
  Total := Total + 1;
end;

procedure P265;
begin
  Total := Total + 1;
end;

procedure P266;
begin
  Total := Total + 1;
end;

procedure P267;
begin
  Total := Total + 1;
end;

procedure P268;
begin
  Total := Total + 1;
end;

procedure P269;
begin
  Total := Total + 1;
end;

procedure P270;
begin
  Total := Total + 1;
end;

procedure P271;
begin
  Total := Total + 1;
end;

procedure P272;
begin
  Total := Total + 1;
end;

procedure P273;
begin
  Total := Total + 1;
end;

procedure P274;
begin
  Total := Total + 1;
end;

procedure P275;
begin
  Total := Total + 1;
end;

procedure P276;
begin
  Total := Total + 1;
end;

procedure P277;
begin
  Total := Total + 1;
end;

procedure P278;
begin
  Total := Total + 1;
end;

procedure P279;
begin
  Total := Total + 1;
end;

procedure P280;
begin
  Total := Total + 1;
end;

procedure P281;
begin
  Total := Total + 1;
end;

procedure P282;
begin
  Total := Total + 1;
end;

procedure P283;
begin
  Total := Total + 1;
end;

procedure P284;
begin
  Total := Total + 1;
end;

procedure P285;
begin
  Total := Total + 1;
end;

procedure P286;
begin
  Total := Total + 1;
end;

procedure P287;
begin
  Total := Total + 1;
end;

procedure P288;
begin
  Total := Total + 1;
end;

procedure P289;
begin
  Total := Total + 1;
end;

procedure P290;
begin
  Total := Total + 1;
end;

procedure P291;
begin
  Total := Total + 1;
end;

procedure P292;
begin
  Total := Total + 1;
end;

procedure P293;
begin
  Total := Total + 1;
end;

procedure P294;
begin
  Total := Total + 1;
end;

procedure P295;
begin
  Total := Total + 1;
end;

procedure P296;
begin
  Total := Total + 1;
end;

procedure P297;
begin
  Total := Total + 1;
end;

procedure P298;
begin
  Total := Total + 1;
end;

procedure P299;
begin
  Total := Total + 1;
end;

procedure P300;
begin
  Total := Total + 1;
end;

procedure P301;
begin
  Total := Total + 1;
end;

procedure P302;
begin
  Total := Total + 1;
end;

procedure P303;
begin
  Total := Total + 1;
end;

procedure P304;
begin
  Total := Total + 1;
end;

procedure P305;
begin
  Total := Total + 1;
end;

procedure P306;
begin
  Total := Total + 1;
end;

procedure P307;
begin
  Total := Total + 1;
end;

procedure P308;
begin
  Total := Total + 1;
end;

procedure P309;
begin
  Total := Total + 1;
end;

procedure P310;
begin
  Total := Total + 1;
end;

procedure P311;
begin
  Total := Total + 1;
end;

procedure P312;
begin
  Total := Total + 1;
end;

procedure P313;
begin
  Total := Total + 1;
end;

procedure P314;
begin
  Total := Total + 1;
end;

procedure P315;
begin
  Total := Total + 1;
end;

procedure P316;
begin
  Total := Total + 1;
end;

procedure P317;
begin
  Total := Total + 1;
end;

procedure P318;
begin
  Total := Total + 1;
end;

procedure P319;
begin
  Total := Total + 1;
end;

procedure P320;
begin
  Total := Total + 1;
end;

procedure P321;
begin
  Total := Total + 1;
end;

procedure P322;
begin
  Total := Total + 1;
end;

procedure P323;
begin
  Total := Total + 1;
end;

procedure P324;
begin
  Total := Total + 1;
end;

procedure P325;
begin
  Total := Total + 1;
end;

procedure P326;
begin
  Total := Total + 1;
end;

procedure P327;
begin
  Total := Total + 1;
end;

procedure P328;
begin
  Total := Total + 1;
end;

procedure P329;
begin
  Total := Total + 1;
end;

procedure P330;
begin
  Total := Total + 1;
end;

procedure P331;
begin
  Total := Total + 1;
end;

procedure P332;
begin
  Total := Total + 1;
end;

procedure P333;
begin
  Total := Total + 1;
end;

procedure P334;
begin
  Total := Total + 1;
end;

procedure P335;
begin
  Total := Total + 1;
end;

procedure P336;
begin
  Total := Total + 1;
end;

procedure P337;
begin
  Total := Total + 1;
end;

procedure P338;
begin
  Total := Total + 1;
end;

procedure P339;
begin
  Total := Total + 1;
end;

procedure P340;
begin
  Total := Total + 1;
end;

procedure P341;
begin
  Total := Total + 1;
end;

procedure P342;
begin
  Total := Total + 1;
end;

procedure P343;
begin
  Total := Total + 1;
end;

procedure P344;
begin
  Total := Total + 1;
end;

procedure P345;
begin
  Total := Total + 1;
end;

procedure P346;
begin
  Total := Total + 1;
end;

procedure P347;
begin
  Total := Total + 1;
end;

procedure P348;
begin
  Total := Total + 1;
end;

procedure P349;
begin
  Total := Total + 1;
end;

procedure P350;
begin
  Total := Total + 1;
end;

procedure P351;
begin
  Total := Total + 1;
end;

procedure P352;
begin
  Total := Total + 1;
end;

procedure P353;
begin
  Total := Total + 1;
end;

procedure P354;
begin
  Total := Total + 1;
end;

procedure P355;
begin
  Total := Total + 1;
end;

procedure P356;
begin
  Total := Total + 1;
end;

procedure P357;
begin
  Total := Total + 1;
end;

procedure P358;
begin
  Total := Total + 1;
end;

procedure P359;
begin
  Total := Total + 1;
end;

procedure P360;
begin
  Total := Total + 1;
end;

procedure P361;
begin
  Total := Total + 1;
end;

procedure P362;
begin
  Total := Total + 1;
end;

procedure P363;
begin
  Total := Total + 1;
end;

procedure P364;
begin
  Total := Total + 1;
end;

procedure P365;
begin
  Total := Total + 1;
end;

procedure P366;
begin
  Total := Total + 1;
end;

procedure P367;
begin
  Total := Total + 1;
end;

procedure P368;
begin
  Total := Total + 1;
end;

procedure P369;
begin
  Total := Total + 1;
end;

procedure P370;
begin
  Total := Total + 1;
end;

procedure P371;
begin
  Total := Total + 1;
end;

procedure P372;
begin
  Total := Total + 1;
end;

procedure P373;
begin
  Total := Total + 1;
end;

procedure P374;
begin
  Total := Total + 1;
end;

procedure P375;
begin
  Total := Total + 1;
end;

procedure P376;
begin
  Total := Total + 1;
end;

procedure P377;
begin
  Total := Total + 1;
end;

procedure P378;
begin
  Total := Total + 1;
end;

procedure P379;
begin
  Total := Total + 1;
end;

procedure P380;
begin
  Total := Total + 1;
end;

procedure P381;
begin
  Total := Total + 1;
end;

procedure P382;
begin
  Total := Total + 1;
end;

procedure P383;
begin
  Total := Total + 1;
end;

procedure P384;
begin
  Total := Total + 1;
end;

procedure P385;
begin
  Total := Total + 1;
end;

procedure P386;
begin
  Total := Total + 1;
end;

procedure P387;
begin
  Total := Total + 1;
end;

procedure P388;
begin
  Total := Total + 1;
end;

procedure P389;
begin
  Total := Total + 1;
end;

procedure P390;
begin
  Total := Total + 1;
end;

procedure P391;
begin
  Total := Total + 1;
end;

procedure P392;
begin
  Total := Total + 1;
end;

procedure P393;
begin
  Total := Total + 1;
end;

procedure P394;
begin
  Total := Total + 1;
end;

procedure P395;
begin
  Total := Total + 1;
end;

procedure P396;
begin
  Total := Total + 1;
end;

procedure P397;
begin
  Total := Total + 1;
end;

procedure P398;
begin
  Total := Total + 1;
end;

procedure P399;
begin
  Total := Total + 1;
end;

procedure P400;
begin
  Total := Total + 1;
end;

procedure P401;
begin
  Total := Total + 1;
end;

procedure P402;
begin
  Total := Total + 1;
end;

procedure P403;
begin
  Total := Total + 1;
end;

procedure P404;
begin
  Total := Total + 1;
end;

procedure P405;
begin
  Total := Total + 1;
end;

procedure P406;
begin
  Total := Total + 1;
end;

procedure P407;
begin
  Total := Total + 1;
end;

procedure P408;
begin
  Total := Total + 1;
end;

procedure P409;
begin
  Total := Total + 1;
end;

procedure P410;
begin
  Total := Total + 1;
end;

procedure P411;
begin
  Total := Total + 1;
end;

procedure P412;
begin
  Total := Total + 1;
end;

procedure P413;
begin
  Total := Total + 1;
end;

procedure P414;
begin
  Total := Total + 1;
end;

procedure P415;
begin
  Total := Total + 1;
end;

procedure P416;
begin
  Total := Total + 1;
end;

procedure P417;
begin
  Total := Total + 1;
end;

procedure P418;
begin
  Total := Total + 1;
end;

procedure P419;
begin
  Total := Total + 1;
end;

procedure P420;
begin
  Total := Total + 1;
end;

procedure P421;
begin
  Total := Total + 1;
end;

procedure P422;
begin
  Total := Total + 1;
end;

procedure P423;
begin
  Total := Total + 1;
end;

procedure P424;
begin
  Total := Total + 1;
end;

procedure P425;
begin
  Total := Total + 1;
end;

procedure P426;
begin
  Total := Total + 1;
end;

procedure P427;
begin
  Total := Total + 1;
end;

procedure P428;
begin
  Total := Total + 1;
end;

procedure P429;
begin
  Total := Total + 1;
end;

procedure P430;
begin
  Total := Total + 1;
end;

procedure P431;
begin
  Total := Total + 1;
end;

procedure P432;
begin
  Total := Total + 1;
end;

procedure P433;
begin
  Total := Total + 1;
end;

procedure P434;
begin
  Total := Total + 1;
end;

procedure P435;
begin
  Total := Total + 1;
end;

procedure P436;
begin
  Total := Total + 1;
end;

procedure P437;
begin
  Total := Total + 1;
end;

procedure P438;
begin
  Total := Total + 1;
end;

procedure P439;
begin
  Total := Total + 1;
end;

procedure P440;
begin
  Total := Total + 1;
end;

procedure P441;
begin
  Total := Total + 1;
end;

procedure P442;
begin
  Total := Total + 1;
end;

procedure P443;
begin
  Total := Total + 1;
end;

procedure P444;
begin
  Total := Total + 1;
end;

procedure P445;
begin
  Total := Total + 1;
end;

procedure P446;
begin
  Total := Total + 1;
end;

procedure P447;
begin
  Total := Total + 1;
end;

procedure P448;
begin
  Total := Total + 1;
end;

procedure P449;
begin
  Total := Total + 1;
end;

procedure P450;
begin
  Total := Total + 1;
end;

procedure P451;
begin
  Total := Total + 1;
end;

procedure P452;
begin
  Total := Total + 1;
end;

procedure P453;
begin
  Total := Total + 1;
end;

procedure P454;
begin
  Total := Total + 1;
end;

procedure P455;
begin
  Total := Total + 1;
end;

procedure P456;
begin
  Total := Total + 1;
end;

procedure P457;
begin
  Total := Total + 1;
end;

procedure P458;
begin
  Total := Total + 1;
end;

procedure P459;
begin
  Total := Total + 1;
end;

procedure P460;
begin
  Total := Total + 1;
end;

procedure P461;
begin
  Total := Total + 1;
end;

procedure P462;
begin
  Total := Total + 1;
end;

procedure P463;
begin
  Total := Total + 1;
end;

procedure P464;
begin
  Total := Total + 1;
end;

procedure P465;
begin
  Total := Total + 1;
end;

procedure P466;
begin
  Total := Total + 1;
end;

procedure P467;
begin
  Total := Total + 1;
end;

procedure P468;
begin
  Total := Total + 1;
end;

procedure P469;
begin
  Total := Total + 1;
end;

procedure P470;
begin
  Total := Total + 1;
end;

procedure P471;
begin
  Total := Total + 1;
end;

procedure P472;
begin
  Total := Total + 1;
end;

procedure P473;
begin
  Total := Total + 1;
end;

procedure P474;
begin
  Total := Total + 1;
end;

procedure P475;
begin
  Total := Total + 1;
end;

procedure P476;
begin
  Total := Total + 1;
end;

procedure P477;
begin
  Total := Total + 1;
end;

procedure P478;
begin
  Total := Total + 1;
end;

procedure P479;
begin
  Total := Total + 1;
end;

procedure P480;
begin
  Total := Total + 1;
end;

procedure P481;
begin
  Total := Total + 1;
end;

procedure P482;
begin
  Total := Total + 1;
end;

procedure P483;
begin
  Total := Total + 1;
end;

procedure P484;
begin
  Total := Total + 1;
end;

procedure P485;
begin
  Total := Total + 1;
end;

procedure P486;
begin
  Total := Total + 1;
end;

procedure P487;
begin
  Total := Total + 1;
end;

procedure P488;
begin
  Total := Total + 1;
end;

procedure P489;
begin
  Total := Total + 1;
end;

procedure P490;
begin
  Total := Total + 1;
end;

procedure P491;
begin
  Total := Total + 1;
end;

procedure P492;
begin
  Total := Total + 1;
end;

procedure P493;
begin
  Total := Total + 1;
end;

procedure P494;
begin
  Total := Total + 1;
end;

procedure P495;
begin
  Total := Total + 1;
end;

procedure P496;
begin
  Total := Total + 1;
end;

procedure P497;
begin
  Total := Total + 1;
end;

procedure P498;
begin
  Total := Total + 1;
end;

procedure P499;
begin
  Total := Total + 1;
end;

procedure P500;
begin
  Total := Total + 1;
end;

procedure P501;
begin
  Total := Total + 1;
end;

procedure P502;
begin
  Total := Total + 1;
end;

procedure P503;
begin
  Total := Total + 1;
end;

procedure P504;
begin
  Total := Total + 1;
end;

procedure P505;
begin
  Total := Total + 1;
end;

procedure P506;
begin
  Total := Total + 1;
end;

procedure P507;
begin
  Total := Total + 1;
end;

procedure P508;
begin
  Total := Total + 1;
end;

procedure P509;
begin
  Total := Total + 1;
end;

procedure P510;
begin
  Total := Total + 1;
end;

procedure P511;
begin
  Total := Total + 1;
end;

begin
  Total := 0;
  P000;
  P511;
  if Total <> 2 then
    Halt(1);
  Halt(0);
end.
