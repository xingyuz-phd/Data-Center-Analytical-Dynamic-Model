function test_dc_vrt
%TEST_DC_VRT Run in RMS/ without the EMT workbooks or a plotting backend.
dt = 0.0005;
t = (0:dt:10)';
v = ones(size(t));
s = struct('window_s',1/60,'samples',64);
r = dc_vrt(t,v,s);
assert(~any(r.backup) && isempty(r.trip) && isempty(r.reconnect));

% The source profile is independent of all EMT measurements.
v = interp1([0 2 2.055 2.5 3.6 10],[1 1 .45 .45 1 1],t);
r = dc_vrt(t,v,s);
check_events(r,2.2595,3.5085);
assert(all(r.voltage(t<2)==1));
assert(all(r.backup == (t>=r.trip & t<r.reconnect)));
% Changing future samples must not change earlier measurements or commands.
edited = v;
edited(t>=2.4) = 1;
shorter = dc_vrt(t,edited,s);
assert(isequal(r.voltage(t<2.4),shorter.voltage(t<2.4)));
assert(isequal(r.backup(t<2.4),shorter.backup(t<2.4)));

% Direct measured input, without an extra meter window. Initialization,
% short excursions and interrupted dwell intervals must not cause a trip.
v = ones(size(t));
v(t<.8 | (t>=2 & t<2.15) | (t>=2.2 & t<2.35)) = .45;
r = dc_vrt(t,v);
assert(~any(r.backup));

% Recovery is interrupted once, and a new sag can trip the UPS again.
v = ones(size(t));
v((t>=2 & t<2.4) | (t>=2.7 & t<2.8) | (t>=3.6 & t<4)) = .45;
r = dc_vrt(t,v);
check_events(r,[2.2;3.8],[3.3;4.5]);
assert(all(r.backup(t>=2.2 & t<3.3)));

% The full RMS curve reaches its final threshold during a sustained 0.8
% pu sag. Reproduce the shorter LV time cap as a separate configuration.
v = ones(size(t));
v(t>=2 & t<5) = .8;
r = dc_vrt(t,v);
check_events(r,3.7,5.5);
capped = dc_vrt(t,v,struct('lv_cap',1,'hv_cap',1.5));
assert(~any(capped.backup));

% A persistent overvoltage can leave an open backup interval at the end.
v = ones(size(t));
v(t>=8) = 1.35;
r = dc_vrt(t,v);
check_events(r,8.2,[]);
assert(r.backup(end));

% A changed delay shifts the command, including on the final sample.
r = dc_vrt([0 1 1.1 1.3],[1 .4 .4 .4],struct('T_delay',.3));
check_events(r,1.3,[]);
r = dc_vrt([0 .2 .3],[.4 .4 1],struct('t_init',0,'T_delay',0,'T_recon',0));
check_events(r,0,.3);
disp('All DC-RMS VRT tests passed.');
end

function check_events(r,trip,reconnect)
assert(numel(r.trip)==numel(trip) && all(abs(r.trip(:)-trip(:))<1e-10));
assert(numel(r.reconnect)==numel(reconnect) && all(abs(r.reconnect(:)-reconnect(:))<1e-10));
end
