function vrt = dc_vrt(t, vg, settings)
%DC_VRT Sampled UPS voltage ride-through logic for a prescribed grid voltage.
%   vrt = dc_vrt(t, vg) accepts time in seconds and measured RMS voltage
%   in p.u. For a source voltage envelope, set settings.window_s to one
%   line cycle. The detector uses only the current sample and past samples.
%   The normal benchmark passes its own voltage, independent of EMT data.
%
%   Parameters are optional fields of settings. The delay timers count
%   consecutive samples in time order. A reversal cancels a pending change.
%   Reconnection is qualified inside the time-dependent VRT envelope.
%   The narrower normal band resets the abnormal-voltage timer.

if nargin < 3
    settings = struct();
end
p = struct('t_init',1, 'T_delay',0.2, 'T_recon',0.5, 'window_s',0, 'samples',64, ...
    'normal',[0.9 1.1], 'lv',[0 .5; .5 .5; 1.5 .7; 2 .9], ...
    'hv',[0 1.3; 1 1.2; 2 1.1], 'lv_cap',Inf, 'hv_cap',Inf);
if ~isstruct(settings) || ~isscalar(settings)
    error('dc_vrt:Config','Use a scalar settings structure.');
end
keys = fieldnames(settings);
for j = 1:numel(keys)
    key = keys{j};
    if ~isfield(p,key)
        error('dc_vrt:Setting','Unknown VRT setting %s.',key);
    end
    p.(key) = settings.(key);
end
validateattributes(t,{'numeric'},{'vector','real','finite','nonempty','increasing'});
validateattributes(vg,{'numeric'},{'vector','real','finite','nonnegative','numel',numel(t)});
validateattributes(p.normal,{'numeric'},{'vector','real','finite','nonnegative','numel',2,'increasing'});
for key = {'t_init','T_delay','T_recon','window_s'}
    validateattributes(p.(key{1}),{'numeric'},{'scalar','real','finite','nonnegative'});
end
validateattributes(p.samples,{'numeric'},{'scalar','real','finite','integer','positive'});
for key = {'lv_cap','hv_cap'}
    validateattributes(p.(key{1}),{'numeric'},{'scalar','real','positive'});
end
t = double(t(:));
vg = double(vg(:));
n = numel(t);
tol = 16*eps(max(1,max(abs(t))));

% Balanced-envelope approximation of the three-phase RMS meter. Resample
% on its own clock and hold the latest complete reading at each control tick.
% The pre-simulation voltage is constant at the first sample.
v = vg;
if p.window_s > 0 && n > 1
    m = p.samples;
    step = p.window_s/m;
    tick = floor((t-t(1)+tol)/step);
    tm = min(t(end),t(1)+(0:tick(end))'*step);
    vm = interp1(t,vg,tm,'linear');
    q = [repmat(vg(1)^2,m-1,1); vm.^2];
    average = filter(ones(m,1)/m,1,q);
    v = sqrt(average(m+tick));
end

% Use the same 'next' tables as the original RMS envelope plot. A normal
% sample resets tau. During an excursion it counts from the last such sample.
vTol = 1e-10;
normal = v >= p.normal(1)-vTol & v <= p.normal(2)+vTol;
last = cummax(max(1,(1:n)'.*normal));
tau = t - t(last);
low = lookup_limit(p.lv, min(tau,p.lv_cap), tol);
high = lookup_limit(p.hv, min(tau,p.hv_cap), tol);
low(normal) = p.normal(1);
high(normal) = p.normal(2);
if any(low>high)
    error('dc_vrt:Envelope','The lower VRT limit exceeds the upper limit.');
end
request = t+tol >= p.t_init & (v < low-vTol | v > high+vTol);
backup = false(n,1);
state = false;
for k = 1:n
    if k==1 || request(k) ~= request(k-1)
        since = t(k);
    end
    if request(k) ~= state
        delay = p.T_recon;
        if request(k)
            delay = p.T_delay;
        end
        if t(k)-since+tol >= delay
            state = request(k);
        end
    end
    backup(k) = state;
end
edge = diff([0; double(backup)]);
vrt = struct('voltage',v, 'tau',tau, 'low',low, 'high',high, ...
    'request',request, 'backup',backup, 'trip',t(edge==1), 'reconnect',t(edge==-1));
end

function y = lookup_limit(curve, tau, tol)
validateattributes(curve,{'numeric'},{'2d','real','finite','nonnegative'});
if size(curve,2)~=2 || size(curve,1)<2 || curve(1,1)~=0 || any(diff(curve(:,1))<=0)
    error('dc_vrt:Curve','Expected [seconds, pu] rows with increasing times starting at zero.');
end
% Hold the terminal limit after the last point and avoid floating-point
% jitter at a breakpoint exactly on the sampling grid.
x = min(max(0,tau-tol),curve(end,1));
y = interp1(curve(:,1),curve(:,2),x,'next');
end
