# Fake PSDK runtime mirroring the public API, to exercise the PokeDebug PSDK menus.
$answers = []   # queued menu labels / :yes / :no
$typed = []     # queued text for NameInput/NumberInput
$log = []
Rec = Struct.new(:id, :db_symbol, :name, :forms)
def mk(id, sym, forms = [0]); Rec.new(id, sym, sym.to_s.capitalize, forms.map { |f| Struct.new(:form).new(f) }); end
DB = {
  :creature => [mk(1, :bulbasaur), mk(25, :pikachu, [0, 1])], :move => [mk(1, :pound), mk(2, :thunder)],
  :item => [mk(1, :potion), mk(2, :oran_berry)], :ability => [mk(9, :static)], :nature => [mk(3, :adamant)]
}
DB.each do |kind, list|
  define_method("data_#{kind}") { |id| list.find { |r| r.db_symbol == id || r.id == id } || mk(0, :__undef__) }
  define_method("each_data_#{kind}") { |&blk| list.each(&blk) }
end
module PFM
  class Skill
    attr_accessor :pp, :ppmax, :db_symbol
    def initialize(sym); @db_symbol = sym; @ppmax = 10; @pp = 10; end
    def name; @db_symbol.to_s; end
    def data; Struct.new(:pp).new(10); end
  end
  class Pokemon
    attr_accessor :id, :level, :exp, :hp, :given_name, :gender, :form, :loyalty, :nature, :mint_nature, :ability, :ability_index,
                  :item_holding, :step_remaining, :skills_set, :iv_hp, :iv_atk, :iv_dfe, :iv_spd, :iv_ats, :iv_dfs,
                  :ev_hp, :ev_atk, :ev_dfe, :ev_spd, :ev_ats, :ev_dfs
    def initialize(id, level, shiny = false)
      @id, @level, @shiny = id, level, shiny
      @skills_set = [Skill.new(:pound)]; @form = 0; @loyalty = 70; @step_remaining = 0
      %w[hp atk dfe spd ats dfs].each { |s| send("iv_#{s}=", 10); send("ev_#{s}=", 0) }
      @hp = max_hp
    end
    def max_hp; 10 + @level + @iv_hp; end
    def db_symbol; data_creature(@id).db_symbol; end
    def name; data_creature(@id).name; end
    def shiny?; @shiny ? true : false; end
    def shiny=(v); @shiny = v; end
    def egg?; @step_remaining > 0; end
    def egg_finish; @step_remaining = 0; end
    def cure; $log << :cure; end
    def status_burn(f); $log << :burn; end
    def exp_list; (0..101).map { |i| i * 100 }; end
    def learn_skill(s); return nil if @skills_set.any? { |k| k.db_symbol == s }; @skills_set << Skill.new(s); true; end
    def replace_skill_index(i, s); @skills_set[i] = Skill.new(s); end
    def forget_skill(s); @skills_set.delete_if { |k| k.db_symbol == s }; end
    def level_up_stat_refresh; @level += 1; end
  end
  class Trainer
    attr_accessor :badges, :playing_girl, :name, :id_boy, :play_time
    def initialize; @badges = Array.new(8, false); @name = "Red"; @play_time = 0; end
    def id; @id_boy.to_i; end
    def set_badge(n, region = 1, value = true); raise "badge out of range #{n}/#{region}" unless (1..8).include?(n) && region == 1; @badges[n - 1] = value; end
    def badge_obtained?(n, region = 1); raise "range" unless (1..8).include?(n) && region == 1; @badges[n - 1]; end
  end
  class Bag
    def initialize; @i = Hash.new(0); end
    def add_item(s, n = 1); @i[s] += n; nil; end
    def remove_item(s, n = 999); @i[s] = [@i[s] - n, 0].max; nil; end
    def item_quantity(s); @i[s]; end
  end
  class Pokedex
    attr_reader :seen, :caught
    def initialize; @seen = []; @caught = []; end
    def enable; end
    def national=(v); $log << :national; end
    def mark_seen(s, form = 0); @seen |= [s]; end
    def mark_captured(s); @caught |= [s]; end
  end
  class Wild; def start_battle(p); $log << [:battle, p.db_symbol, p.level]; end; end
  class GameState
    attr_accessor :actors, :bag, :trainer, :pokedex, :money, :repel_count, :wild_battle
    def initialize; @actors = []; @bag = Bag.new; @trainer = Trainer.new; @pokedex = Pokedex.new; @money = 100; @repel_count = 0; @wild_battle = Wild.new; end
    def add_pokemon(p); @actors << p; true; end
    def heal_party; $log << :heal_party; end
    def storage; nil; end
  end
  def self.game_state; @gs ||= GameState.new; end
end
module GamePlay
  class NameInput
    attr_reader :return_name
    def initialize(default, max); @return_name = default; @max = max; end
    def main; t = $typed.shift; @return_name = t.to_s if t; self; end
  end
  class NumberInput < NameInput; end
end
class FakeScene
  def display_message_and_wait(msg, start = 1, *choices)
    return 0 if choices.empty?
    want = $answers.shift
    raise "script exhausted at menu #{msg.inspect}: #{choices.inspect}" if want.nil?
    return(want == :yes ? 0 : 1) if want == :yes || want == :no
    i = choices.index(want) || choices.index { |c| c.to_s.include?(want) }
    raise "no option #{want.inspect} in #{msg.inspect}: #{choices.inspect}" unless i
    i
  end
end
class FakeSwitches < Hash; end
$scene = FakeScene.new
$game_switches = FakeSwitches.new
$game_variables = {}
$game_temp = Struct.new(:player_new_map_id, :player_new_x, :player_new_y, :player_new_direction, :player_transferring).new
$game_map = Struct.new(:map_id, :need_refresh).new(1, false)
$game_player = Struct.new(:x, :y).new(5, 5)
module Graphics; def self.update; end; end

menu_path = File.expand_path(ARGV[0] || "../Source Code/pokedebug_menu.rb", ARGV[0] ? Dir.pwd : File.dirname(__FILE__))
require "tmpdir"
Dir.chdir(Dir.mktmpdir)
load menu_path
DM = DeveloperMenu
raise "PSDK not detected" unless DM::PSDKCompat.active?
$fails = 0
def check(name, answers, typed = [])
  $answers = answers.dup; $typed = typed.dup
  DM.instance_variable_set(:@close_menu_stack_requested, false)
  DM.logged_errors.clear if DM.respond_to?(:logged_errors)
  yield
  ok = $answers.empty? && $typed.empty?
  raise "unused script #{$answers.inspect} #{$typed.inspect}" unless ok
  puts "ok   #{name}"
rescue Exception => e
  $fails += 1
  puts "FAIL #{name}: #{e.class}: #{e.message[0, 200]}"
end
gs = PFM.game_state
def expect(c, m = "assertion"); raise m unless c; end
check("add pokemon", ["Pikachu", :yes], ["20"]) { DM.psdk_add_pokemon; expect(gs_ = PFM.game_state.actors.size == 1); p = PFM.game_state.actors[0]; expect(p.level == 20 && p.shiny?) }
mon = gs.actors[0]
def run_party(answers, typed = []); DM.psdk_party_pokemon_menu(PFM.game_state.actors[0], 0); end
check("level exact", ["Level", "Back"], ["50"]) { run_party([]); expect(mon.level == 50, "level=#{mon.level}") }
check("nickname", ["Nickname", "Back"], ["Sparky"]) { run_party([]); expect(mon.given_name == "Sparky") }
check("species/form", ["Species", "Bulbasaur", "Species", "Pikachu", "Form", "Form 1", "Back"]) { run_party([]); expect(mon.id == 25 && mon.form == 1) }
check("shiny off", ["Shiny", "Back"]) { run_party([]); expect(!mon.shiny?) }
check("gender nature ability", ["Gender", "Female", "Nature", "Adamant", "Ability", "Static", "Back"]) { run_party([]); expect(mon.gender == 2 && mon.nature == 3 && mon.ability == 9) }
check("held item", ["Held Item", "Choose item", "Potion", "Back"]) { run_party([]); expect(mon.item_holding == 1) }
check("moves", ["Moves", "Learn", "Thunder", "pound", "Forget", "Back", "Back"]) { run_party([]); expect(mon.skills_set.map { |s| s.db_symbol } == [:thunder]) }
check("ivs evs", ["IVs", "Set all to 31", "Back", "EVs", "Attack", "Back", "Back"], ["252"]) { run_party([]); expect(mon.iv_spd == 31 && mon.ev_atk == 252) }
check("friend/status/heal", ["Friendship", "Status", "Burn", "Heal", "Back"], ["255"]) { run_party([]); expect(mon.loyalty == 255 && $log.include?(:burn), "loyalty=#{mon.loyalty.inspect} log=#{$log.inspect}") }
check("duplicate + delete", ["Duplicate", "Delete", :yes]) { run_party([]); expect(gs.actors.size == 1) }
check("search picker", ["Search", "Oran"], ["oran", "5"]) { DM.psdk_add_item; expect(gs.bag.item_quantity(:oran_berry) == 5, "qty") }
check("fill bag", [], ["3"]) { DM.item_fill(0); expect(gs.bag.item_quantity(:potion) == 3) }
check("money", [], ["5000"]) { DM.psdk_edit_money; expect(gs.money == 5000, "money=#{gs.money}") }
check("number empty keeps value", [], [""]) { DM.psdk_edit_money; expect(gs.money == 5000) }
check("badges", ["Badge 8", "Give all", "Back"]) { DM.player_badges; expect(gs.trainer.badges.all?) }
check("rename player", [], ["Ash"]) { DM.psdk_rename_player; expect(gs.trainer.name == "Ash", gs.trainer.name) }
check("pokedex catch all", ["Catch all"]) { DM.psdk_pokedex_menu; expect(gs.pokedex.caught.size == 2) }
check("wild battle", ["Bulbasaur"], ["7"]) { DM.psdk_wild_battle; expect($log.include?([:battle, :bulbasaur, 7])) }
check("warp", [:yes, :yes], ["12", "3", "4"]) { DM.psdk_warp; expect($game_temp.player_new_map_id == 12 && $game_temp.player_transferring) }
check("switch", [:yes], ["4", "0"]) { DM.psdk_switches; expect($game_switches[4] == true) }
check("variable", [:yes], ["2", "99", "0"]) { DM.psdk_variables; expect($game_variables[2] == 99) }
check("repel", [], ["250"]) { DM.psdk_repel; expect(gs.repel_count == 250) }
check("heal party", []) { DM.heal_party; expect($log.include?(:heal_party)) }
check("menu_party", ["Pikachu", "Back", "Back"]) { DM.menu_party }
%w[menu_pokemon menu_item menu_player menu_engine menu_extras].each do |m|
  check("open #{m}", ["Back"]) { DM.send(m) }
end
puts "failures: #{$fails}"
exit($fails == 0 ? 0 : 1)
