'use strict';
'require view';
'require rpc';
'require ui';
'require poll';

var callGetLog = rpc.declare({
	object: 'luci.campus_login',
	method: 'get_log',
	params: [ 'lines' ],
	expect: {}
});

var callClearLog = rpc.declare({
	object: 'luci.campus_login',
	method: 'clear_log',
	expect: {}
});

return view.extend({
	load: function() {
		return L.resolveDefault(callGetLog(200), {});
	},

	render: function(initial) {
		initial = initial || {};

		var pathLabel = E('span', { 'style': 'color:#666;margin-left:8px;font-size:90%;' },
			'日志文件：' + (initial.path || '/var/log/campus_login.log'));

		var textarea = E('textarea', {
			'id': 'campus-log-viewer',
			'readonly': 'readonly',
			'wrap': 'off',
			'rows': '24',
			'style': 'width:100%;font-family:monospace;font-size:12px;line-height:1.45;background:#1e1e1e;color:#d4d4d4;padding:10px;border-radius:4px;box-sizing:border-box;'
		}, initial.log || '（暂无日志）');

		function updateLog() {
			return L.resolveDefault(callGetLog(200), {}).then(function(res) {
				res = res || {};
				if (res.path) {
					pathLabel.textContent = '日志文件：' + res.path;
				}
				textarea.value = res.log || '（暂无日志）';
				textarea.scrollTop = textarea.scrollHeight;
			});
		}

		var btnRefresh = E('button', {
			'type': 'button',
			'class': 'btn cbi-button cbi-button-action',
			'style': 'margin-right:8px;',
			'click': function() {
				updateLog();
			}
		}, '刷新日志');

		var btnClear = E('button', {
			'type': 'button',
			'class': 'btn cbi-button cbi-button-reset',
			'click': function() {
				if (!window.confirm('确定要清空运行日志吗？')) return;
				callClearLog().then(function() {
					ui.addNotification(null, E('p', '日志已清空。'), 'info');
					return updateLog();
				});
			}
		}, '清空日志');

		poll.add(updateLog, 10);

		return E('div', { 'class': 'cbi-map' }, [
			E('h2', {}, '校园宽带认证 - 运行日志'),
			E('div', { 'class': 'cbi-section' }, [
				E('div', { 'style': 'margin-bottom:10px;display:flex;align-items:center;flex-wrap:wrap;gap:6px;' }, [
					btnRefresh, btnClear, pathLabel
				]),
				textarea
			])
		]);
	},

	handleSaveApply: null,
	handleSave: null,
	handleReset: null
});
