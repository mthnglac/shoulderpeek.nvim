local h = dofile("tests/helpers.lua")
local history = require("shoulderpeek.history")
local spec = require("shoulderpeek.spec")
local title = require("shoulderpeek.title")

describe("history", function()
	it("drops what is ahead when a new place is added", function()
		local three = history.push(history.push(history.push(history.new(), { "a" }), { "b" }), { "c" })
		local changed = history.push(history.move(three, -2), { "d" })
		assert.are.same({ { "a" }, { "d" } }, changed.entries)
		assert.are.equal(3, #three.entries)
		assert.is_nil(history.move(changed, 1))
	end)
end)

describe("title", function()
	it("names the library a file is from", function()
		local gems = "/x/.rbenv/versions/4.0.2/lib/ruby/gems/4.0.0/gems/"
		assert.are.equal("activerecord 8.0.2", title.library(gems .. "activerecord-8.0.2/lib/active_record/base.rb"))
		assert.are.equal("nokogiri 1.18.0", title.library(gems .. "nokogiri-1.18.0-arm64-darwin/lib/nokogiri.rb"))
		assert.are.equal("Ruby 4.0.0", title.library("/x/.rbenv/versions/4.0.2/lib/ruby/4.0.0/set.rb"))
		assert.are.equal("@ember/object", title.library("/p/node_modules/@ember/object/index.js"))
		assert.is_nil(title.library("/p/app/models/trip.rb"))
	end)

	it("shortens the start of the trail", function()
		local names = { "trip.rb", "vehicle.rb", "user.rb:42" }
		assert.are.equal("trip.rb › vehicle.rb › user.rb:42", title.trail(names, 60))
		assert.are.equal("… › user.rb:42", title.trail(names, 15))
	end)
end)

describe("spec", function()
	it("finds the test of a file and the file of a test", function()
		local root = h.project({
			["app/models/trip.rb"] = { "class Trip", "end" },
			["app/models/admin/trip.rb"] = { "class Admin::Trip", "end" },
			["spec/models/trip_spec.rb"] = { "" },
			["spec/models/admin/trip_spec.rb"] = { "" },
			["app/controllers/trips_controller.rb"] = { "" },
			["spec/requests/trips_spec.rb"] = { "" },
			["src/run.ts"] = { "" },
			["src/run.test.ts"] = { "" },
		})
		local function first(path)
			return (spec.find(root .. "/" .. path)[1] or ""):sub(#root + 2)
		end
		assert.are.equal("spec/models/trip_spec.rb", first("app/models/trip.rb"))
		assert.are.equal("spec/models/admin/trip_spec.rb", first("app/models/admin/trip.rb"))
		assert.are.equal("app/models/trip.rb", first("spec/models/trip_spec.rb"))
		assert.are.equal("spec/requests/trips_spec.rb", first("app/controllers/trips_controller.rb"))
		assert.are.equal("app/controllers/trips_controller.rb", first("spec/requests/trips_spec.rb"))
		assert.are.equal("src/run.test.ts", first("src/run.ts"))
		assert.are.equal("src/run.ts", first("src/run.test.ts"))
	end)

	it("goes to the part about the method", function()
		local lines = { "RSpec.describe Trip do", '  describe "#finished?" do', '  describe "#finish" do' }
		assert.are.equal(3, spec.line_about(lines, "finish"))
		assert.are.equal(2, spec.line_about(lines, "finished?"))
		assert.are.equal(1, spec.line_about(lines, "other"))
	end)
end)
