clear
clc
close all
clear all

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
%%%% load soil maps in Campania (Allocca et al., 2023)
%%%% Expected values
MTX=readtable('dati interpolati_MAT');
ID=MTX{:,1};
X=MTX{:,2};
Y=MTX{:,3};
CaCo3=MTX{:,4};
OM=MTX{:,5};
Sand=MTX{:,6};
Clay=MTX{:,7};
BD=MTX{:,8};
pH=MTX{:,9};
gravel=MTX{:,10};

%%%% Confidence intervals (ll=lower limit; ul=upper limit)
MTX=readtable('Confidence intervals_MAT');
ID=MTX{:,1};
X=MTX{:,2};
Y=MTX{:,3};
llCaCO3=MTX{:,4};
ulCaCO3=MTX{:,5};
llClay=MTX{:,6};
ulClay=MTX{:,7};
llOM=MTX{:,8};
ulOM=MTX{:,9};
llSand=MTX{:,10};
ulSand=MTX{:,11};
llBD=MTX{:,12};
ulBD=MTX{:,13};
llgravel=MTX{:,14};
ulgravel=MTX{:,15};
llpH=MTX{:,16};
ulpH=MTX{:,17};

%%% calculate standard deviation of Sand, Clay and Bulk density to run the
%%% Monte Carlo analysis

stdCl1=abs((llClay-Clay)/(2*1.96));stdCl2=abs((ulClay-Clay)/(2*1.96));
stdSa1=abs((llSand-Sand)/(2*1.96));stdSa2=abs((ulSand-Sand)/(2*1.96));
stdBD1=abs((llBD-BD)/(2*1.96));stdBD2=abs((ulBD-BD)/(2*1.96));

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
Dim=5;

for i=1:length(Clay)
    ClR(1:Dim,i) = normrnd(Clay(i),stdCl1(i),[Dim,1]);
    SaR(1:Dim,i) = normrnd(Sand(i),stdSa1(i),[Dim,1]);
    BDR(1:Dim,i) = normrnd(BD(i),stdBD1(i),[Dim,1]);

    clay100=ClR(1:Dim,i)';
    sand100=SaR(1:Dim,i)';
    por=1-BDR(1:Dim,i)'./2.65;
    %%%%% Rawls and Brakensiek, 1985
    hbRB(1:Dim,i)=exp(5.3396738+0.185*clay100-2.484*por-0.002*clay100.^2-0.044*sand100.*por-0.6175*clay100.*por +0.0014*sand100.^2.*por.^2-0.009*clay100.^2.*por.^2-0.00002*sand100.^2.*clay100+0.009*clay100.^2.*por-0.00072*sand100.^2.*por+0.0000054*clay100.^2.*sand100+0.500*por.^2.*clay100);
    lambdaRB(1:Dim,i)=exp(-0.784+0.018*sand100-1.062*por -0.00005*sand100.^2-0.003*clay100.^2+1.111*por.^2-0.031*sand100.*por +0.0003*sand100.^2.*por.^2-0.0061*clay100.^2.*por.^2-0.00000235*sand100.^2.*clay100+0.008*clay100.^2.*por -0.007*por.^2.*clay100);
    thRB= -0.018+0.0009*sand100+0.00513*clay100+0.029*por -0.0002*clay100.^2-0.001*sand100.*por - 0.0002*clay100.^2.*por.^2+0.0003*clay100.^2.*por -0.002*por.^2.*clay100;
    indt=find(thRB)<0; thRB(indt)=0;
    thetarRB(1:Dim,i)=thRB;

    % KsRB=24*9.579e5*0.0138*(lambdaRB./(lambdaRB+2)).*(por./hbRB.^2); % cm/d from Nasta et al. 2013 WRR
    alphaRB(1:Dim,i)=1./hbRB(1:Dim,i);

    EL=1.3;%log10(hbRB);
    EU=4.3;
    IWC_BC(1:Dim,i)=1/(EU-EL).*((thetarRB(1:Dim,i).*EU-((por'-thetarRB(1:Dim,i))./(lambdaRB(1:Dim,i)*log(10)).*(1./((alphaRB(1:Dim,i).*10.^EU).^lambdaRB(1:Dim,i)))))-((thetarRB(1:Dim,i).*EL-((por'-thetarRB(1:Dim,i))./(lambdaRB(1:Dim,i)*log(10)).*(1./((alphaRB(1:Dim,i).*10.^EL).^lambdaRB(1:Dim,i)))))));
    
    
end


meanIWC=nanmean(IWC_BC)';
medianIWC=nanmedian(IWC_BC)';
stdIWC=nanstd(IWC_BC)';
minIWC=nanmin(IWC_BC)';
maxIWC=nanmax(IWC_BC)';
TBL_IWC=[meanIWC stdIWC];
%save TBL_IWC.txt TBL_IWC -ascii

FS=30;
L=length(X); 
figure(6)
scatter(X,Y,2,mean(IWC_BC)','filled')
colorbar
A=colormap(jet);
B=A(length(A):-1:1,:); 
colormap(B)
set(gca,'fontsize',FS,'linewidth',1);
xlabel('Easting (m)','fontsize',FS)   %titolo dell'asse x
ylabel('Northing (m)','fontsize',FS)   %titolo dell'asse y
grid on
caxis([0.1 0.5])

%%%%%%%% Count how many times nodal IWC is higher than 75th percentile
for i=1%:length(Clay)
    indi = find(IWC_BC(:,i)>prctile(IWC_BC(:,i),75));
    if isempty(indi)==0
        TIMES75(i,1)=length(indi);
    else
        TIMES75(i,1)=nan;
    end
end

% figure(1)
% hist(IWC_BC)
% set(gca,'XLim',[0 0.5]);
% 
% hFC=100;
% hWP=15000;
% FC_BC = thetarRB+(por-thetarRB) .* (hbRB./hFC).^lambdaRB;
% WP_BC = thetarRB+(por-thetarRB) .* (hbRB./hWP).^lambdaRB;
% PAW_BC=FC_BC-WP_BC;
% 
% figure(2)
% hist(PAW_BC)
% set(gca,'XLim',[0 0.5]);








%%%%%% Weynants2009 + VG WRF
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
% MTX=[0	0	0	0.63553655	0.001280761	-0.163091007	-4.300342003	-0.009685121	0.013776394	0	-0.099239162	-1.084606919	-0.023565438	-0.008504304	0.000136994	1.958158463	0	0.030844953	-0.614161013	-0.15655571];
% 
% Ts=MTX(4) + MTX(5) .* clay100 + MTX(6) .*BD;
% Tr=0;
% alfavg=exp(MTX(7) + MTX(8) .* clay100 + MTX(9) .* sand100 + MTX(10) .* BD + MTX(11) .* OC);
% ennevg=exp(MTX(12) + MTX(13) .* clay100 + MTX(14).* sand100 + MTX(15) .* sand100.^2)+1;
% ndata=length(Ts);
% %
% % compute FC and PW
% FC = zeros(ndata,1);
% HFC = 100.00;
% PW = zeros(ndata,1);
% HPW = 15000.00;
% for i=1:ndata
%     TTs=Ts(i);
%     TTr=Tr;
%     Alf=alfavg(i);
%     En=ennevg(i);
%     theta = @(x,TTs,TTr,Alf,En) TTr+(TTs-TTr)./((1+(Alf.*x).^En).^(1-1./En));
%     x = HFC;
%     th1 = theta(x,TTs,TTr,Alf,En);
%     FC_VG(i) = th1;
%     y = HPW;
%     th2 = theta(y,TTs,TTr,Alf,En);
%     PW_VG(i) = th2;
% end
% % compute PAW and AWC according to Model #1
% PAW_VG = zeros(ndata,1);
% for i=1:ndata
%     PAW_VG(i) = FC_VG(i)-PW_VG(i);
% end
% %
% % % Fix the lower (HLL) and upper (HUL) limits
% % % of the matric suction (h) to compute IntegralWaterCapacity (IWC)
% HLL = 100.00;
% HUL = 15000.00;
% Hinf = log10(HLL);
% Hsup = log10(HUL);
% % % compute AWC from d(theta)dh of WRF_vG
% % AWC = zeros(ndata,1);
% % AWC0 = zeros(ndata,1);
% % for i=1:ndata
% %     TTs=Ts(i);
% %     TTr=Tr(i);
% %     Alf=alfavg(i);
% %     En=ennevg(i);
% %     Em=1-1/En;
% %     DT = @(x,TTs,TTr,Alf,En,Em) -(TTs-TTr).*(Alf*En*Em*(Alf.*x).^(En-1))./((Alf.*x).^En).^(Em+1);
% %     AWC0(i) = integral(@(x) DT(x,TTs,TTr,Alf,En,Em),HLL,HUL);
% %     AWC(i) = AWC0(i);
% % end
% %
% % compute IWC from WRF_vG - Model #2a (h linear)
% IWC_VG = zeros(ndata,1);
% IWC0 = zeros(ndata,1);
% for i=1:ndata
%     TTs=Ts(i);
%     TTr=Tr;
%     Alf=alfavg(i);
%     En=ennevg(i);
%     theta = @(x,TTs,TTr,Alf,En) TTr+(TTs-TTr)./((1+(Alf.*x).^En).^(1-1./En));
%     IWC0(i) = integral(@(x) theta(x,TTs,TTr,Alf,En),HLL,HUL);
%     IWC_VG(i) = IWC0(i)/(HUL-HLL);
% end
% %
% % compute IWC from log10WRF_vG - Model #2b (h log-transformed)
% LIWC_VG = zeros(ndata,1);
% LIWC0 = zeros(ndata,1);
% for i=1:ndata
%     TTs=Ts(i);
%     TTr=Tr;
%     Alf=alfavg(i);
%     En=ennevg(i);
%     Ltheta = @(x,TTs,TTr,Alf,En) TTr+(TTs-TTr)./((1+(Alf.*10.^x).^En).^(1-1./En));
%     LIWC0(i) = integral(@(x) Ltheta(x,TTs,TTr,Alf,En),Hinf,Hsup);
%     LIWC_VG(i) = LIWC0(i)/(Hsup-Hinf);
% end
% %
% % XV=X;YV=Y;
% % in=find(isnan(IWC_VG)==1 | IWC_VG==0);IWC_VG(in)=[];XV(in)=[];YV(in)=[];PAW_VG(in)=[];
% % inl=find(isnan(LIWC_VG)==1 | LIWC_VG==0);LIWC_VG(inl)=[];
% 
% figure(3)
% hist(IWC_VG)
% set(gca,'XLim',[0 0.5]);
% 
% figure(4)
% hist(LIWC_VG)
% set(gca,'XLim',[0 0.5]);
% 
% figure(5)
% hist(PAW_VG)
% set(gca,'XLim',[0 0.5]);
% 

% 
% figure(7)
% scatter(XV,YV,2,PAW_VG,'filled')
% colorbar
% A=colormap(jet);
% B=A(length(A):-1:1,:); 
% colormap(B)
% set(gca,'fontsize',FS,'linewidth',1);
% xlabel('Easting (m)','fontsize',FS)   %titolo dell'asse x
% ylabel('Northing (m)','fontsize',FS)   %titolo dell'asse y
% grid on
% caxis([0 0.5])
% 

% 


