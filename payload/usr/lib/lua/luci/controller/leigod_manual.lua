module("luci.controller.leigod_manual", package.seeall)

local CONFIG = "leigod_manual"
local SECTION = "config"

local function trim(value)
	local normalized = (value or ""):gsub("^%s+", ""):gsub("%s+$", "")
	return normalized
end

local function valid_ipv4(value)
	if type(value) ~= "string" or not value:match("^%d+%.%d+%.%d+%.%d+$") then
		return false
	end
	for part in value:gmatch("%d+") do
		local n = tonumber(part)
		if n == nil or n < 0 or n > 255 then
			return false
		end
	end
	return true
end

local function normalize_mac(value)
	if type(value) ~= "string" then
		return nil
	end
	local hex = value:lower():gsub("[^0-9a-f]", "")
	if #hex ~= 12 then
		return nil
	end
	return hex
end

local function dashed_mac(hex)
	return (hex:gsub("^(%x%x)(%x%x)(%x%x)(%x%x)(%x%x)(%x%x)$", "%1:%2:%3:%4:%5:%6"))
end

local function list_contains(list, value)
	for _, item in ipairs(list or {}) do
		if item == value then
			return true
		end
	end
	return false
end

local function json_reply(payload, status)
	local http = require("luci.http")
	http.status(status or 200)
	http.header("Cache-Control", "no-store")
	http.prepare_content("application/json")
	http.write_json(payload)
end

local function require_post_token()
	local http = require("luci.http")
	local dispatcher = require("luci.dispatcher")
	local context = dispatcher.context or {}
	local request_token = http.formvalue("token")

	if http.getenv("REQUEST_METHOD") ~= "POST" then
		json_reply({ ok = false, error = "仅允许 POST 请求" }, 405)
		return false
	end
	if not request_token or request_token ~= context.authtoken then
		json_reply({ ok = false, error = "会话令牌无效，请刷新页面后重试" }, 403)
		return false
	end
	return true
end

local function get_cursor()
	return require("luci.model.uci").cursor()
end

local function get_selected_macs(uci)
	local cursor = uci or get_cursor()
	local values = cursor:get_list(CONFIG, SECTION, "selected_macs") or {}
	local selected = {}
	for _, value in ipairs(values) do
		local mac = normalize_mac(value)
		if mac and not list_contains(selected, mac) then
			selected[#selected + 1] = mac
		end
	end
	return selected
end

local function get_enabled(uci)
	local cursor = uci or get_cursor()
	return cursor:get(CONFIG, SECTION, "enabled") == "1"
end

local function get_manual_ip(uci)
	local cursor = uci or get_cursor()
	return cursor:get(CONFIG, SECTION, "manual_ip") or ""
end

local function read_device_inventory()
	local fs = require("nixio.fs")
	local devices = {}
	local leases = {}

	if fs.access("/tmp/dhcp.leases") then
		local data = fs.readfile("/tmp/dhcp.leases") or ""
		for line in data:gmatch("[^\r\n]+") do
			local _, mac, ip, name = line:match("^(%S+)%s+(%S+)%s+(%S+)%s+(%S+)")
			local key = normalize_mac(mac)
			if key and valid_ipv4(ip) then
				leases[key] = { ip = ip, name = name }
				devices[key] = {
					mac_hex = key,
					mac = dashed_mac(key),
					ip = ip,
					name = (name ~= "*" and name ~= "") and name or "未知设备",
					online = false,
					lease = true,
					arp = false
				}
			end
		end
	end

	if fs.access("/proc/net/arp") then
		local data = fs.readfile("/proc/net/arp") or ""
		local first = true
		for line in data:gmatch("[^\r\n]+") do
			if first then
				first = false
			else
				local ip, _, flags, mac = line:match("^(%S+)%s+(%S+)%s+(%S+)%s+(%S+)")
				local key = normalize_mac(mac)
				if flags == "0x2" and key and valid_ipv4(ip) then
					if not devices[key] then
						devices[key] = {
							mac_hex = key,
							mac = dashed_mac(key),
							ip = ip,
							name = "未知设备",
							lease = false,
							arp = true
						}
					end
					devices[key].ip = ip
					devices[key].online = true
					devices[key].arp = true
					if devices[key].name == "未知设备" and leases[key] and leases[key].name ~= "*" then
						devices[key].name = leases[key].name
					end
				end
			end
		end
	end

	return devices
end

local function run_jsonfilter(expression, path)
	local util = require("luci.util")
	local command = string.format(
		"jsonfilter -e '%s' < '%s' 2>/dev/null",
		expression:gsub("'", ""),
		path:gsub("'", "")
	)
	return trim(util.exec(command))
end

local function get_task_details()
	local fs = require("nixio.fs")
	local util = require("luci.util")
	local tcp_port, udp_port

	if fs.access("/tmp/acc/PC_acc_data.json") then
		tcp_port = tonumber(run_jsonfilter("@.basic_info.listen_tcp_port", "/tmp/acc/PC_acc_data.json"))
		udp_port = tonumber(run_jsonfilter("@.basic_info.listen_udp_port", "/tmp/acc/PC_acc_data.json"))
	end

	local core_state = 0
	if fs.access("/tmp/acc/acc_core_conf.json") then
		core_state = tonumber(run_jsonfilter("@.acceleration[0].PC.state", "/tmp/acc/acc_core_conf.json")) or 0
	end

	local worker_running = util.exec("ps w 2>/dev/null | grep '[a]cc-gw.*-r acc -t PC'") ~= ""

	return {
		pc_state = core_state,
		pc_active = core_state == 1,
		worker_running = worker_running,
		tcp_port = tcp_port,
		udp_port = udp_port
	}
end

local function get_tproxy_stats()
	local util = require("luci.util")
	local stats = {
		packets = 0,
		bytes = 0,
		tcp_packets = 0,
		tcp_bytes = 0,
		udp_packets = 0,
		udp_bytes = 0
	}
	local output = util.exec("iptables -t mangle -L GAMEACC -vnx 2>/dev/null") or ""

	for line in output:gmatch("[^\r\n]+") do
		if line:find("target_PC", 1, true) then
			local packets, bytes, target, protocol = line:match("^%s*(%d+)%s+(%d+)%s+(%S+)%s+(%S+)")
			packets = tonumber(packets)
			bytes = tonumber(bytes)
			if target == "TPROXY" and packets and bytes then
				stats.packets = stats.packets + packets
				stats.bytes = stats.bytes + bytes
				if protocol == "tcp" then
					stats.tcp_packets = stats.tcp_packets + packets
					stats.tcp_bytes = stats.tcp_bytes + bytes
				elseif protocol == "udp" then
					stats.udp_packets = stats.udp_packets + packets
					stats.udp_bytes = stats.udp_bytes + bytes
				end
			end
		end
	end

	return stats
end

local function get_activity_details()
	local fs = require("nixio.fs")
	local path = "/tmp/acc/log/acc_PC.log"
	local nodes = {}
	local rates = {}
	local flows = {}

	if not fs.access(path) then
		return {}, rates, flows
	end

	local data = fs.readfile(path) or ""
	for line in data:gmatch("[^\r\n]+") do
		local timestamp = line:match("^(%d%d%d%d%-%d%d%-%d%d %d%d:%d%d:%d%d)")

		local server, port, loss, delay, records = line:match(
			"server%(fd:%d+%):([%d%.]+):(%d+).-lost_persent:([%d%.]+)%s+average_delay:([%d%.]+)%s+ms.-record_count:(%d+)"
		)
		if server and port then
			local key = server .. ":" .. port
			nodes[key] = {
				server = server,
				port = tonumber(port) or port,
				delay = tonumber(delay) or 0,
				loss = tonumber(loss) or 0,
				records = tonumber(records) or 0,
				updated = timestamp or ""
			}
		end

		if line:find("Current rate", 1, true) then
			local domain = line:match("target domain::(.-), target_ip::")
			local target = line:match("target_ip::([^,]+), local_ip::")
			local local_ip = line:match("local_ip::([%d%.]+):%d+%)%:")
			local rate, unit = line:match("%)%:%s*([%d%.]+)%s*([%w/]+)%s*$")
			if local_ip and rate and unit then
				rates[local_ip] = {
					rate = tonumber(rate) or 0,
					unit = unit,
					domain = domain or "",
					target = target or "",
					updated = timestamp or ""
				}
			end
		end

		local local_ip, remote, via, accelerated = line:match(
			"local%s+([%d%.]+):%d+%s+%<%-%>%s+remote%s+([%d%.]+:%d+)%s+by%s+([%d%.]+:%d+),%s+is_acc%((%d+)%)"
		)
		local remote_port = remote and remote:match(":(%d+)$")
		if local_ip and accelerated == "1" and remote and via and remote_port ~= "53" then
			flows[local_ip] = {
				remote = remote,
				via = via,
				updated = timestamp or ""
			}
		end
	end

	local node_list = {}
	for _, node in pairs(nodes) do
		node_list[#node_list + 1] = node
	end
	table.sort(node_list, function(a, b)
		if a.delay == b.delay then
			return a.server < b.server
		end
		return a.delay < b.delay
	end)

	return node_list, rates, flows
end

local function ipset_contains(ip)
	if not valid_ipv4(ip) then
		return false
	end
	local util = require("luci.util")
	local result = trim(util.exec(
		"ipset test target_PC '" .. ip .. "' >/dev/null 2>&1 && printf 1 || printf 0"
	))
	return result == "1"
end

local function ping_latency(ip)
	if not valid_ipv4(ip) then
		return nil
	end
	local util = require("luci.util")
	local output = util.exec("ping -c 1 -W 1 '" .. ip .. "' 2>/dev/null") or ""
	local value = output:match("time=([%d%.]+)%s*ms")
	if value then
		return tonumber(value)
	end
	return nil
end

local function collect_state()
	local uci = get_cursor()
	local selected_macs = get_selected_macs(uci)
	local enabled = get_enabled(uci)
	local manual_ip = get_manual_ip(uci)
	local devices = read_device_inventory()
	local task = get_task_details()
	local stats = get_tproxy_stats()
	local nodes, rates, flows = get_activity_details()

	for _, mac_hex in ipairs(selected_macs) do
		if not devices[mac_hex] then
			devices[mac_hex] = {
				mac_hex = mac_hex,
				mac = dashed_mac(mac_hex),
				ip = "",
				name = "已选设备（当前未发现）",
				online = false,
				lease = false,
				arp = false
			}
		end
	end

	local device_list = {}
	for _, device in pairs(devices) do
		device.selected = list_contains(selected_macs, device.mac_hex)
		device.targeted = device.selected and ipset_contains(device.ip)

		if device.selected and device.online and device.ip ~= "" then
			device.lan_delay = ping_latency(device.ip)
		end
		if device.ip ~= "" then
			device.rate = rates[device.ip]
			device.last_flow = flows[device.ip]
		end

		if not device.selected then
			device.state = "available"
		elseif not enabled then
			device.state = "disabled"
		elseif not device.online or device.ip == "" then
			device.state = "offline"
		elseif task.pc_active and device.targeted then
			device.state = "active"
		elseif task.pc_active then
			device.state = "pending"
		else
			device.state = "waiting"
		end

		device_list[#device_list + 1] = device
	end

	table.sort(device_list, function(a, b)
		local aip = a.ip ~= "" and a.ip or "~"
		local bip = b.ip ~= "" and b.ip or "~"
		if aip == bip then
			return a.mac_hex < b.mac_hex
		end
		return aip < bip
	end)

	local best_delay, worst_delay, delay_sum
	for _, node in ipairs(nodes) do
		best_delay = best_delay and math.min(best_delay, node.delay) or node.delay
		worst_delay = worst_delay and math.max(worst_delay, node.delay) or node.delay
		delay_sum = (delay_sum or 0) + node.delay
	end

	local average_delay
	if #nodes > 0 then
		average_delay = delay_sum / #nodes
	end

	return {
		ok = true,
		time = os.date("%Y-%m-%d %H:%M:%S"),
		config = {
			enabled = enabled,
			manual_ip = manual_ip,
			selected_macs = selected_macs
		},
		devices = device_list,
		task = task,
		stats = stats,
		nodes = nodes,
		latency = {
			best = best_delay,
			worst = worst_delay,
			average = average_delay
		}
	}
end

function index()
	require("luci.i18n")
	entry(
		{ "admin", "services", "leigod_manual" },
		template("leigod/manual"),
		translate("雷神辅助插件"),
		55
	)
	entry({ "admin", "services", "leigod_manual", "state" }, call("api_state")).leaf = true
	entry({ "admin", "services", "leigod_manual", "add" }, call("api_add")).leaf = true
	entry({ "admin", "services", "leigod_manual", "remove" }, call("api_remove")).leaf = true
	entry({ "admin", "services", "leigod_manual", "settings" }, call("api_settings")).leaf = true
	entry({ "admin", "services", "leigod_manual", "activity" }, call("api_activity")).leaf = true
end

function api_state()
	json_reply(collect_state())
end

function api_activity()
	local http = require("luci.http")
	local util = require("luci.util")
	local limit = math.floor(tonumber(http.formvalue("lines")) or 300)
	if limit < 100 then
		limit = 100
	elseif limit > 2000 then
		limit = 2000
	end
	local output = util.exec("tail -n " .. limit .. " /tmp/acc/log/acc_PC.log 2>/dev/null") or ""
	local lines = {}

	for line in output:gmatch("[^\r\n]+") do
		lines[#lines + 1] = line
	end

	local direct_pc_lobby = trim(util.exec(
		"ipset test direct_PC '122.188.44.139' >/dev/null 2>&1 && printf 1 || printf 0"
	)) == "1"

	json_reply({
		ok = true,
		time = os.date("%Y-%m-%d %H:%M:%S"),
		direct_pc_lobby = direct_pc_lobby,
		lines = lines
	})
end

function api_add()
	if not require_post_token() then
		return
	end

	local mac = normalize_mac(require("luci.http").formvalue("mac"))
	if not mac then
		json_reply({ ok = false, error = "设备 MAC 地址无效" }, 400)
		return
	end

	local uci = get_cursor()
	local selected = get_selected_macs(uci)
	if not list_contains(selected, mac) then
		selected[#selected + 1] = mac
		uci:set_list(CONFIG, SECTION, "selected_macs", selected)
		uci:commit(CONFIG)
	end

	json_reply({ ok = true, selected_macs = selected })
end

function api_remove()
	if not require_post_token() then
		return
	end

	local mac = normalize_mac(require("luci.http").formvalue("mac"))
	if not mac then
		json_reply({ ok = false, error = "设备 MAC 地址无效" }, 400)
		return
	end

	local uci = get_cursor()
	local selected = get_selected_macs(uci)
	local next_list = {}
	for _, item in ipairs(selected) do
		if item ~= mac then
			next_list[#next_list + 1] = item
		end
	end
	uci:set_list(CONFIG, SECTION, "selected_macs", next_list)
	uci:commit(CONFIG)

	json_reply({ ok = true, selected_macs = next_list })
end

function api_settings()
	if not require_post_token() then
		return
	end

	local http = require("luci.http")
	local enabled = http.formvalue("enabled") == "1" and "1" or "0"
	local apply = http.formvalue("apply") == "1"
	local manual = trim(http.formvalue("manual_ip") or "")
	local normalized = {}

	for value in manual:gmatch("[^,%s]+") do
		if not valid_ipv4(value) then
			json_reply({ ok = false, error = "额外手动 IPv4 格式无效：" .. value }, 400)
			return
		end
		normalized[#normalized + 1] = value
	end

	local uci = get_cursor()
	uci:set(CONFIG, SECTION, "enabled", enabled)
	uci:set(CONFIG, SECTION, "manual_ip", table.concat(normalized, ","))
	uci:commit(CONFIG)
	if apply then
		require("luci.util").exec("/etc/init.d/leigod-manual-sync reload >/dev/null 2>&1")
	end

	json_reply({ ok = true })
end
