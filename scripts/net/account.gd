class_name Account
## The player's account is one random code kept on this device. Whoever has it has the account.


static func uuid() -> String:
	var bytes := Crypto.new().generate_random_bytes(16)
	bytes[6] = (bytes[6] & 0x0f) | 0x40
	bytes[8] = (bytes[8] & 0x3f) | 0x80
	var h := bytes.hex_encode()
	return "%s-%s-%s-%s-%s" % [h.substr(0, 8), h.substr(8, 4), h.substr(12, 4), h.substr(16, 4), h.substr(20, 12)]


static func is_valid(text: String) -> bool:
	return RegEx.create_from_string("^[0-9a-f]{8}-([0-9a-f]{4}-){3}[0-9a-f]{12}$").search(text) != null


## Follows --profile=2 like the online identity does.
static func _path() -> String:
	return OnlineSession._profile_path().replace("online", "account")


## Made on first use.
static func code() -> String:
	var file := ConfigFile.new()
	file.load(_path())
	var saved: String = file.get_value("me", "code", "")
	if not is_valid(saved):
		saved = uuid()
		save(saved)
	return saved


static func save(text: String) -> void:
	var file := ConfigFile.new()
	file.set_value("me", "code", text)
	file.save(_path())
