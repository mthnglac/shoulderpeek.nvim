-- Who calls it, in the languages of the parsers that CI builds. Without a parser the test fails instead of being
-- skipped: a silent skip would look like support.
local callers = require("shoulderpeek.callers")

local function around(file, lines, lnum, col)
	local found = callers.enclosing_in("/x/" .. file, lines, lnum, col or 2)
	return found and found.name, found and found.is_test or false
end

describe("callers in Ruby", function()
	before_each(function()
		assert(vim.treesitter.language.add("ruby"), "the Treesitter parser for Ruby is not installed")
	end)

	it("names methods, also those of the class", function()
		local lines = {
			"class Order",
			"  def total",
			"    lines.sum { |line| price(line) }",
			"  end",
			"  def self.report",
			"    total",
			"  end",
			"  def paid? = total.zero?",
			"  validate total",
			"end",
		}
		assert.are.equal("total", (around("order.rb", lines, 3, 25)))
		assert.are.equal("report", (around("order.rb", lines, 6, 4)))
		assert.are.equal("paid?", (around("order.rb", lines, 8, 14)))
		assert.is_nil(around("order.rb", lines, 9, 11), "a class body is not a function")
	end)

	it("names RSpec and Minitest tests", function()
		local rspec = {
			'describe "#total" do',
			"  let(:order) { Order.new }",
			'  it "adds up the prices" do',
			"    expect(order.total).to eq(100)",
			"  end",
			"end",
		}
		local name, is_test = around("order_spec.rb", rspec, 4, 17)
		assert.truthy(vim.startswith(name, 'it "adds up the prices"'), name)
		assert.is_true(is_test)

		local minitest = { "class OrderTest", "  def test_total", "    order.total", "  end", "end" }
		assert.are.equal("test_total", (around("order_test.rb", minitest, 3, 10)))
	end)
end)

describe("callers in JavaScript", function()
	before_each(function()
		assert(vim.treesitter.language.add("javascript"), "the Treesitter parser for JavaScript is not installed")
	end)

	it("names functions, methods and functions in variables", function()
		local lines = {
			"function plain() { total() }",
			"const arrow = () => { total() }",
			"const old = function () { total() }",
			"class Cart { sum() { total() } }",
			"const value = total()",
		}
		assert.are.equal("plain", (around("cart.js", lines, 1, 19)))
		assert.are.equal("arrow", (around("cart.js", lines, 2, 22)))
		assert.are.equal("old", (around("cart.js", lines, 3, 26)))
		assert.are.equal("sum", (around("cart.js", lines, 4, 21)))
		assert.is_nil(around("cart.js", lines, 5, 14), "a variable is not a function")
	end)

	it("names tests", function()
		local name, is_test = around("cart.test.js", { 'it("adds up", () => {', "  total()", "})" }, 2, 2)
		assert.truthy(vim.startswith(name, 'it("adds up"'), name)
		assert.is_true(is_test)
	end)
end)
