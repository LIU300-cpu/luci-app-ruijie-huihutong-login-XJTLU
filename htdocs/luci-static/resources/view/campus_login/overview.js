'use strict';
'require view';
'require form';
'require rpc';
'require ui';
'require poll';
'require dom';

var callGetStatus = rpc.declare({
	object: 'luci.campus_login',
	method: 'get_status',
	expect: {}
});

var callDoLogin = rpc.declare({
	object: 'luci.campus_login',
	method: 'do_login',
	params: [ 'force' ],
	expect: {}
});

var callDoLogout = rpc.declare({
	object: 'luci.campus_login',
	method: 'do_logout',
	expect: {}
});

var callSyncService = rpc.declare({
	object: 'luci.campus_login',
	method: 'sync_service',
	expect: {}
});

function formatBadge(state) {
	if (state === 'online') {
		return E('span', {
			'style': 'display:inline-block;padding:2px 10px;border-radius:10px;font-weight:bold;color:#fff;background:#2e7d32;'
		}, '已在线');
	}
	if (state === 'offline') {
		return E('span', {
			'style': 'display:inline-block;padding:2px 10px;border-radius:10px;font-weight:bold;color:#fff;background:#e65100;'
		}, '未认证');
	}
	return E('span', {
		'style': 'display:inline-block;padding:2px 10px;border-radius:10px;font-weight:bold;color:#fff;background:#607d8b;'
	}, '无法判断');
}

function renderStatusContent(st) {
	st = st || {};
	var cronText = st.cron_active
		? ('已生效（' + (st.cron_entry || '') + '）')
		: '未启用';

	return E('div', { 'class': 'table' }, [
		E('div', { 'class': 'tr' }, [
			E('div', { 'class': 'td left', 'style': 'width:25%;font-weight:bold;' }, '当前网络状态'),
			E('div', { 'class': 'td left' }, [
				formatBadge(st.state),
				st.detail ? E('span', { 'style': 'margin-left:10px;color:#666;font-size:90%;' }, st.detail) : ''
			])
		]),
		E('div', { 'class': 'tr' }, [
			E('div', { 'class': 'td left', 'style': 'font-weight:bold;' }, '最近认证时间'),
			E('div', { 'class': 'td left' }, st.last_auth || '暂无记录')
		]),
		E('div', { 'class': 'tr' }, [
			E('div', { 'class': 'td left', 'style': 'font-weight:bold;' }, '受控 WAN 接口'),
			E('div', { 'class': 'td left' }, (st.wan_iface || 'wan') + '（退出登录/强制重登将重置此接口以清除网关会话）')
		]),
		E('div', { 'class': 'tr' }, [
			E('div', { 'class': 'td left', 'style': 'font-weight:bold;' }, '定时任务状态'),
			E('div', { 'class': 'td left' }, cronText)
		])
	]);
}

return view.extend({
	load: function() {
		return L.resolveDefault(callGetStatus(), {});
	},

	render: function(initialStatus) {
		var statusBox = E('div', { 'id': 'campus-status-box' }, [
			renderStatusContent(initialStatus)
		]);
		var outputBox = E('pre', {
			'id': 'campus-action-output',
			'style': 'display:none;margin-top:10px;padding:10px;background:#1e1e1e;color:#d4d4d4;border-radius:4px;max-height:220px;overflow:auto;white-space:pre-wrap;font-size:12px;'
		});

		var busy = false;
		var actionButtons = [];

		function setBusy(flag) {
			busy = flag;
			actionButtons.forEach(function(btn) {
				btn.disabled = flag;
			});
		}

		function refreshStatus() {
			return L.resolveDefault(callGetStatus(), {}).then(function(st) {
				dom.content(statusBox, renderStatusContent(st));
				return st;
			});
		}

		function runAction(label, promiseFn) {
			if (busy) return;
			setBusy(true);
			outputBox.style.display = 'block';
			outputBox.textContent = '正在执行：' + label + ' ...';
			return promiseFn().then(function(res) {
				res = res || {};
				outputBox.textContent = res.output || (res.ok ? (label + '成功') : (label + '失败（code=' + res.code + '）'));
				if (res.ok) {
					ui.addNotification(null, E('p', label + '已完成。'), 'info');
				} else {
					ui.addNotification(null, E('p', label + '失败，请查看下方输出或运行日志。'), 'warning');
				}
				return refreshStatus();
			}).catch(function(err) {
				outputBox.textContent = '调用失败：' + (err && err.message ? err.message : String(err));
				ui.addNotification(null, E('p', label + '调用异常：' + err), 'error');
			}).finally(function() {
				setBusy(false);
			});
		}

		var btnLogin = E('button', {
			'type': 'button',
			'class': 'btn cbi-button cbi-button-apply',
			'style': 'margin-right:8px;',
			'click': function() {
				runAction('立即登录', function() { return callDoLogin(false); });
			}
		}, '立即登录');

		var btnForce = E('button', {
			'type': 'button',
			'class': 'btn cbi-button cbi-button-action',
			'style': 'margin-right:8px;',
			'click': function() {
				runAction('强制重登', function() { return callDoLogin(true); });
			}
		}, '强制重登');

		var btnLogout = E('button', {
			'type': 'button',
			'class': 'btn cbi-button cbi-button-reset',
			'style': 'margin-right:8px;',
			'click': function() {
				runAction('退出登录（下线）', function() { return callDoLogout(); });
			}
		}, '退出登录（下线）');

		var btnRefresh = E('button', {
			'type': 'button',
			'class': 'btn cbi-button',
			'click': function() {
				if (busy) return;
				setBusy(true);
				refreshStatus().finally(function() { setBusy(false); });
			}
		}, '刷新状态');

		actionButtons.push(btnLogin, btnForce, btnLogout, btnRefresh);

		var statusSection = E('div', { 'class': 'cbi-section' }, [
			E('h3', {}, '运行状态与快捷操作'),
			statusBox,
			E('div', { 'style': 'margin-top:12px;' }, [
				btnLogin, btnForce, btnLogout, btnRefresh
			]),
			outputBox
		]);

		// UCI 表单
		var m, s, o;
		m = new form.Map('campus_login', '校园宽带认证',
			'基于 eportal + SSO 协议的校园宽带自动认证与下线管理。修改配置后请点击页面右下角「保存并应用」。');

		s = m.section(form.NamedSection, 'main', 'campus_login');
		s.addremove = false;
		s.anonymous = false;

		s.tab('basic', '基本设置');
		s.tab('schedule', '自动认证策略');
		s.tab('advanced', '高级设置');

		// --- 基本设置 ---
		o = s.taboption('basic', form.Flag, 'enabled', '启用服务',
			'开启后允许定时任务及自动触发策略生效；关闭后仅保留上方手动按钮。');
		o.rmempty = false;

		o = s.taboption('basic', form.Value, 'phone', '手机号',
			'用于 SSO 登录的校园宽带账号（纯数字）。');
		o.datatype = 'uinteger';
		o.placeholder = '例如：13800138000';

		o = s.taboption('basic', form.Value, 'uid_last8', '证件号后 8 位（识别号）',
			'用于 SSO 校验的身份识别号后 8 位。');
		o.password = true;
		o.placeholder = '证件号后 8 位';

		o = s.taboption('basic', form.ListValue, 'service', '宽带运营商',
			'对应校园网准入的 serviceName 参数。');
		o.value('chinaTelecom', '中国电信 (chinaTelecom)');
		o.value('chinaMobile', '中国移动 (chinaMobile)');
		o.value('chinaUnicom', '中国联通 (chinaUnicom)');
		o.default = 'chinaTelecom';

		// --- 自动认证策略 ---
		o = s.taboption('schedule', form.Flag, 'cron_enabled', '启用每日定时检测与认证',
			'按下方 Cron 表达式定时运行认证守卫任务（失败重试 3 次）。');
		o.default = '1';
		o.rmempty = false;

		o = s.taboption('schedule', form.Value, 'cron_schedule', 'Cron 定时表达式',
			'标准 5 段 Cron 格式（分 时 日 月 周），建议每天一次以免触发风控。请确认路由器时区为 Asia/Shanghai。');
		o.value('0 4 * * *', '每天 04:00 (0 4 * * *)');
		o.value('0 6 * * *', '每天 06:00 (0 6 * * *)');
		o.value('0 7 * * *', '每天 07:00 (0 7 * * *)');
		o.default = '0 4 * * *';
		o.depends('cron_enabled', '1');

		o = s.taboption('schedule', form.Flag, 'cron_relogin', '定时任务先下线再重登（重置 24h 周期）',
			'默认关闭。开启后，到达定时点即使当前已在线，也会先重置 WAN 下线再立即重新认证，从而把网关 24 小时断网重登窗口固定在凌晨无人使用时。');
		o.default = '0';
		o.rmempty = false;
		o.depends('cron_enabled', '1');

		o = s.taboption('schedule', form.Flag, 'auto_on_up', '开机 / WAN 上线自动检测登录',
			'默认关闭。开启后在路由器启动或 WAN 口重新获取 IP 时延迟 5 秒执行一次状态检测，未认证则自动登录（主动点退出登录时会自动抑制触发）。');
		o.default = '0';
		o.rmempty = false;

		// --- 高级设置 ---
		o = s.taboption('advanced', form.Value, 'wan_iface', 'WAN 接口名',
			'退出登录（ifdown/ifup）与热插拔监听使用的 OpenWrt 逻辑接口名，通常为 wan。');
		o.default = 'wan';

		o = s.taboption('advanced', form.Value, 'gateway', '认证网关地址',
			'校园网 eportal 网关 IP（端口固定 8080），默认 10.10.16.101。');
		o.datatype = 'host';
		o.default = '10.10.16.101';

		o = s.taboption('advanced', form.Value, 'client_id', 'SSO Client ID',
			'OAuth 准入请求的 client_id，通常无需修改。');
		o.default = '6d6bc6f3b5f04107a5fc1c62e39dd5f4';

		o = s.taboption('advanced', form.Value, 'log_file', '日志文件路径',
			'超过 200KB 自动轮转为 .1；默认存放在内存盘 /var/log/campus_login.log 保护闪存。');
		o.default = '/var/log/campus_login.log';

		poll.add(function() {
			if (!busy) {
				return refreshStatus();
			}
		}, 15);

		return m.render().then(function(formEl) {
			return E('div', {}, [ statusSection, formEl ]);
		});
	},

	handleSaveApply: function(ev, mode) {
		return this.super('handleSaveApply', [ ev, mode ]).then(function() {
			return L.resolveDefault(callSyncService(), {});
		});
	}
});
