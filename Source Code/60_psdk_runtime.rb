# PSDK-native menu surface. The generic PokeDebug implementation deliberately
# supports many Essentials generations; PSDK has different save objects and
# database records, so only actions backed by a real PSDK operation are exposed.
if defined?(DeveloperMenu::PSDKCompat) && DeveloperMenu::PSDKCompat.active?
  module DeveloperMenu
    class << self
      def psdk_state
        DeveloperMenu::PSDKCompat.game_state
      end

      def psdk_trainer
        state = psdk_state
        state && state.respond_to?(:trainer) ? state.trainer : nil
      end

      def psdk_bag
        state = psdk_state
        state && state.respond_to?(:bag) ? state.bag : nil
      end

      def psdk_data_entries(type)
        adapter = engine_adapter_for(:data)
        result = adapter ? adapter.data_entries(type) : nil
        result && result[0] ? result[1] : []
      rescue StandardError => error
        log_error("PSDK Data Entries #{type}", error)
        []
      end

      def psdk_item_key?(item)
        return true if item.respond_to?(:socket) && item.socket.to_i == 5
        return !!item.is_limited if item.respond_to?(:is_limited)
        return !!item.is_limited? if item.respond_to?(:is_limited?)
        false
      rescue StandardError
        false
      end

      def psdk_item_symbol(item)
        return item.db_symbol if item.respond_to?(:db_symbol)
        return item.id if item.respond_to?(:id)
        nil
      end

      def psdk_bag_quantity(symbol)
        bag = psdk_bag
        return 0 unless bag && symbol
        return bag.item_quantity(symbol).to_i if bag.respond_to?(:item_quantity)
        return bag.quantity(symbol).to_i if bag.respond_to?(:quantity)
        0
      rescue StandardError
        0
      end


      def psdk_enable_native_debug_only
        prompt = "Enable the game's native Debug Mode and disable the PokeDebug Device? Save once afterwards before uninstalling or copying the save."
        return false unless Kernel.pbConfirmMessage(prompt)
        path = DeveloperMenu::PSDKCompat.native_debug_only_flag_path
        File.open(path, "w") { |file| file.puts("native_debug_only=true") }
        $DEBUG = true
        remove_pokedebug_device!
        @close_menu_stack_requested = true
        Kernel.pbMessage("Native Debug Mode is ON. The PokeDebug Device was removed. Save the game once to permanently clean this save.")
        true
      rescue StandardError => error
        log_error("Enable PSDK Native Debug Only", error)
        Kernel.pbMessage(engine_failure_message("enable native Debug Mode"))
        false
      end

      def engine_field_effects
        loop do
          enabled = defined?(@walk_through_walls) && @walk_through_walls
          commands = [(enabled ? "[Y] Walk Through Walls" : "[  ] Walk Through Walls"), menu_back_label]
          choice = Kernel.pbMessage("FIELD EFFECTS | PSDK", commands, -1)
          break if choice < 0 || choice == commands.length - 1
          @walk_through_walls = !enabled
          if defined?($game_player) && $game_player && $game_player.respond_to?(:through=)
            $game_player.through = @walk_through_walls
          end
        end
      end



      def item_fill(mode)
        bag = psdk_bag
        return Kernel.pbMessage(engine_failure_message("access the PSDK bag")) unless bag && bag.respond_to?(:add_item)
        params = ChooseNumberParams.new
        params.setRange(1, 999)
        params.setInitialValue(1)
        quantity = Kernel.pbMessageChooseNumber(_INTL("Choose the number of items."), params).to_i
        return if quantity <= 0
        added = 0
        failed = 0
        psdk_data_entries(:Item).each_with_index do |item, index|
          symbol = psdk_item_symbol(item)
          next unless symbol && symbol != :__undef__ && symbol != DeveloperMenu::PSDKCompat::DEVICE_ITEM_ID
          key_item = psdk_item_key?(item)
          next if mode == 1 && key_item
          next if mode == 2 && !key_item
          amount = key_item ? 1 : quantity
          begin
            bag.add_item(symbol, amount)
            added += 1
          rescue StandardError
            failed += 1
          end
          Graphics.update if defined?(Graphics) && (index % 50) == 0
        end
        Kernel.pbMessage(_INTL("Bag updated. Added: {1}. Failed: {2}.", added, failed))
      rescue StandardError => error
        log_error("PSDK Fill Bag", error)
        Kernel.pbMessage(engine_failure_message("fill the PSDK bag"))
      end

      def item_empty
        return unless Kernel.pbConfirmMessage(_INTL("Empty Bag? The PokeDebug Device will be preserved."))
        bag = psdk_bag
        return Kernel.pbMessage(engine_failure_message("access the PSDK bag")) unless bag && bag.respond_to?(:remove_item)
        removed = 0
        psdk_data_entries(:Item).each_with_index do |item, index|
          symbol = psdk_item_symbol(item)
          next unless symbol && symbol != :__undef__ && symbol != DeveloperMenu::PSDKCompat::DEVICE_ITEM_ID
          quantity = psdk_bag_quantity(symbol)
          next if quantity <= 0
          bag.remove_item(symbol, quantity)
          removed += 1
          Graphics.update if defined?(Graphics) && (index % 50) == 0
        end
        Kernel.pbMessage(_INTL("The Bag was cleared ({1} item types removed).", removed))
      rescue StandardError => error
        log_error("PSDK Empty Bag", error)
        Kernel.pbMessage(engine_failure_message("empty the PSDK bag"))
      end


      # ---- generic PSDK helpers -------------------------------------------
      def psdk_say(text)
        Kernel.pbMessage(text)
      end

      def psdk_menu_closing?
        @close_menu_stack_requested ? true : false
      end

      # Returns the chosen index or nil when the player backs out.
      def psdk_choose(title, labels, start = -1)
        choice = Kernel.pbMessage(title, labels + [menu_back_label], start)
        return nil if choice.nil? || choice < 0 || choice >= labels.length
        choice
      end

      def psdk_number(prompt, minimum, maximum, initial)
        params = ChooseNumberParams.new
        params.setRange(minimum, maximum)
        params.setInitialValue(initial.to_i)
        params.setCancelValue(initial.to_i)
        Kernel.pbMessageChooseNumber(prompt, params).to_i
      end

      def psdk_entry_label(record)
        name = record.respond_to?(:name) ? record.name.to_s : ""
        name = record.db_symbol.to_s if name.strip == ""
        name
      rescue StandardError
        record.db_symbol.to_s
      end

      def psdk_entries(type)
        list = []
        psdk_data_entries(type).each do |record|
          next unless record.respond_to?(:db_symbol)
          symbol = record.db_symbol
          next if symbol == :__undef__ || symbol == DeveloperMenu::PSDKCompat::DEVICE_ITEM_ID
          list << [psdk_entry_label(record), symbol]
        end
        list
      end

      # Paged, searchable picker. Returns a db_symbol or nil.
      def psdk_pick(title, type)
        all = psdk_entries(type)
        if all.empty?
          psdk_say(engine_failure_message("read the PSDK database"))
          return nil
        end
        filtered = all
        page = 0
        per_page = 8
        loop do
          pages = [(filtered.length + per_page - 1) / per_page, 1].max
          page = 0 if page >= pages
          page = pages - 1 if page < 0
          shown = filtered[page * per_page, per_page] || []
          labels = ["[Search]", "[Next page]", "[Previous page]"] + shown.map { |entry| entry[0] }
          choice = psdk_choose(_INTL("{1} ({2}/{3})", title, page + 1, pages), labels)
          return nil unless choice
          case choice
          when 0
            query = DeveloperMenu::PSDKCompat.enter_text("", 20).to_s.strip.downcase
            matches = all.select { |entry| entry[0].downcase.include?(query) || entry[1].to_s.downcase.include?(query) }
            if query != "" && matches.empty?
              psdk_say(_INTL("No match for {1}.", query))
            else
              filtered = query == "" ? all : matches
              page = 0
            end
          when 1
            page += 1
          when 2
            page -= 1
          else
            return shown[choice - 3][1]
          end
        end
      end

      def psdk_record(method_name, id)
        DeveloperMenu::PSDKCompat.call_global(method_name, id)
      end

      def psdk_new_pokemon(symbol, level, shiny = false)
        PFM::Pokemon.new(psdk_record(:data_creature, symbol).id, level.to_i, shiny)
      end

      def psdk_party
        state = psdk_state
        state && state.respond_to?(:actors) ? state.actors : []
      end

      def psdk_nickname(pokemon)
        nick = pokemon.respond_to?(:given_name) ? pokemon.given_name.to_s : ""
        nick == "" ? pokemon.name.to_s : nick
      end

      def psdk_clamp_hp(pokemon)
        return unless pokemon.respond_to?(:max_hp) && pokemon.respond_to?(:hp=)
        pokemon.hp = pokemon.max_hp if pokemon.hp.to_i > pokemon.max_hp.to_i
      end

      def heal_party
        state = psdk_state
        return psdk_say(engine_failure_message("access the party")) unless state && state.respond_to?(:heal_party)
        state.heal_party
        psdk_say(_INTL("Party healed."))
      rescue StandardError => error
        log_error("PSDK Heal Party", error)
        psdk_say(engine_failure_message("heal the party"))
      end

      # ---- Pokemon ----------------------------------------------------------
      def menu_pokemon
        menu = [
          battle_menu_entry(:pokemon_quick_status, "Quick Status") { show_pokemon_menu_status },
          battle_menu_entry(:pokemon_add, "Add Pokemon") { psdk_add_pokemon },
          battle_menu_entry(:pokemon_heal_party, "Heal Party") { heal_party },
          battle_menu_entry(:engine_open_pc, "Open PC") { open_pc_menu },
          battle_menu_entry(:psdk_pokedex, "Pokedex Tools") { psdk_pokedex_menu },
          battle_menu_entry(:pokemon_export_ids, "Export Species IDs") { dump_ids(:Species, "Pokemon_ID_List.txt") }
        ]
        render_dynamic_menu(_INTL("POKEMON | Party {1}/6", psdk_party.length), menu)
      end

      def psdk_add_pokemon
        symbol = psdk_pick("SPECIES", :Species)
        return unless symbol
        level = psdk_number(_INTL("Level:"), 1, 100, 5)
        shiny = Kernel.pbConfirmMessage(_INTL("Make it shiny?"))
        pokemon = psdk_new_pokemon(symbol, level, shiny)
        if psdk_state.add_pokemon(pokemon)
          psdk_say(_INTL("{1} was added.", pokemon.name))
        else
          psdk_say(_INTL("Party and boxes are full."))
        end
      rescue StandardError => error
        log_error("PSDK Add Pokemon", error)
        psdk_say(engine_failure_message("add this Pokemon"))
      end

      def psdk_party_pokemon_menu(pokemon, index)
        commands = ["Quick Status", "Heal / Restore PP", "Level", "Nickname", "Species", "Form",
                    "Shiny", "Gender", "Nature", "Ability", "Held Item", "Moves", "IVs", "EVs",
                    "Friendship", "Status", "Hatch Egg", "Duplicate", "Delete"]
        last = -1
        loop do
          break if psdk_menu_closing?
          title = _INTL("{1} | Lv.{2}", psdk_nickname(pokemon), pokemon.level)
          choice = psdk_choose(title, commands, last)
          break unless choice
          last = choice
          case commands[choice]
          when "Quick Status" then show_pokemon_summary(pokemon)
          when "Heal / Restore PP" then psdk_heal_one(pokemon)
          when "Level" then psdk_edit_level(pokemon)
          when "Nickname" then psdk_edit_nickname(pokemon)
          when "Species" then psdk_edit_species(pokemon)
          when "Form" then psdk_edit_form(pokemon)
          when "Shiny" then psdk_toggle_shiny(pokemon)
          when "Gender" then psdk_edit_gender(pokemon)
          when "Nature" then psdk_edit_nature(pokemon)
          when "Ability" then psdk_edit_ability(pokemon)
          when "Held Item" then psdk_edit_held_item(pokemon)
          when "Moves" then psdk_edit_moves(pokemon)
          when "IVs" then psdk_edit_stats(pokemon, "iv", 31)
          when "EVs" then psdk_edit_stats(pokemon, "ev", 252)
          when "Friendship"
            pokemon.loyalty = psdk_number(_INTL("Friendship:"), 0, 255, pokemon.loyalty)
          when "Status" then psdk_edit_status(pokemon)
          when "Hatch Egg" then psdk_hatch(pokemon)
          when "Duplicate"
            copy = Marshal.load(Marshal.dump(pokemon))
            added = psdk_state.add_pokemon(copy)
            psdk_say(added ? _INTL("Duplicated.") : _INTL("Party and boxes are full."))
          when "Delete"
            if psdk_party.length <= 1
              psdk_say(_INTL("The last party member cannot be deleted."))
            elsif Kernel.pbConfirmMessage(_INTL("Delete {1}?", psdk_nickname(pokemon)))
              psdk_party.delete_at(index)
              break
            end
          end
        end
      rescue StandardError => error
        log_error("PSDK Party Pokemon Menu", error)
        psdk_say(engine_failure_message("edit this Pokemon"))
      end

      def psdk_heal_one(pokemon)
        pokemon.cure if pokemon.respond_to?(:cure)
        pokemon.hp = pokemon.max_hp
        pokemon.skills_set.each { |skill| skill.pp = skill.ppmax if skill }
        psdk_say(_INTL("{1} was healed.", psdk_nickname(pokemon)))
      end

      # Never use level_up_stat_refresh here: it raises the level by one.
      def psdk_edit_level(pokemon)
        level = psdk_number(_INTL("Level:"), 1, 100, pokemon.level)
        if pokemon.respond_to?(:level=)
          pokemon.level = level
        else
          pokemon.instance_variable_set(:@level, level)
        end
        pokemon.exp = pokemon.exp_list[level].to_i if pokemon.respond_to?(:exp_list) && pokemon.respond_to?(:exp=)
        psdk_clamp_hp(pokemon)
      end

      def psdk_edit_nickname(pokemon)
        return psdk_say(unsupported_feature_message("Pokemon nickname")) unless pokemon.respond_to?(:given_name=)
        name = DeveloperMenu::PSDKCompat.enter_text(psdk_nickname(pokemon), 12).to_s.strip
        pokemon.given_name = (name == "" ? nil : name)
      end

      def psdk_edit_species(pokemon)
        symbol = psdk_pick("SPECIES", :Species)
        return unless symbol
        return psdk_say(unsupported_feature_message("Pokemon species")) unless pokemon.respond_to?(:id=)
        pokemon.id = psdk_record(:data_creature, symbol).id
        pokemon.form = 0 if pokemon.respond_to?(:form=)
        psdk_clamp_hp(pokemon)
      end

      def psdk_edit_form(pokemon)
        return psdk_say(unsupported_feature_message("Pokemon form")) unless pokemon.respond_to?(:form=)
        record = psdk_record(:data_creature, pokemon.db_symbol)
        forms = record.respond_to?(:forms) ? record.forms.map { |entry| entry.form } : [pokemon.form.to_i]
        choice = psdk_choose("FORM", forms.map { |form| _INTL("Form {1}", form) })
        return unless choice
        pokemon.form = forms[choice]
        psdk_clamp_hp(pokemon)
      end

      def psdk_toggle_shiny(pokemon)
        value = !pokemon.shiny?
        pokemon.shiny = value
        # A force-shiny flag set at creation overrides the personality code.
        pokemon.instance_variable_set(:@shiny, value)
        psdk_say(value ? _INTL("It is now shiny.") : _INTL("It is no longer shiny."))
      end

      def psdk_edit_gender(pokemon)
        return psdk_say(unsupported_feature_message("Pokemon gender")) unless pokemon.respond_to?(:gender=)
        choice = psdk_choose("GENDER", ["Male", "Female"])
        pokemon.gender = choice + 1 if choice
      end

      def psdk_edit_nature(pokemon)
        symbol = psdk_pick("NATURE", :Nature)
        return unless symbol
        entry = psdk_data_entries(:Nature).find { |record| record.db_symbol == symbol }
        return unless entry
        pokemon.nature = entry.id
        pokemon.mint_nature = nil if pokemon.respond_to?(:mint_nature=)
        psdk_clamp_hp(pokemon)
      end

      def psdk_edit_ability(pokemon)
        symbol = psdk_pick("ABILITY", :Ability)
        return unless symbol
        pokemon.ability = psdk_record(:data_ability, symbol).id
        # Without this, update_ability would restore the species ability.
        pokemon.ability_index = nil if pokemon.respond_to?(:ability_index=)
      end

      def psdk_edit_held_item(pokemon)
        choice = psdk_choose("HELD ITEM", ["Choose item", "Remove item"])
        return unless choice
        return pokemon.item_holding = 0 if choice == 1
        symbol = psdk_pick("ITEMS", :Item)
        pokemon.item_holding = psdk_record(:data_item, symbol).id if symbol
      end

      def psdk_edit_moves(pokemon)
        loop do
          moves = pokemon.skills_set.compact
          labels = moves.map { |skill| _INTL("{1} {2}/{3}", skill.name, skill.pp, skill.ppmax) }
          labels << "[Learn a move]" if moves.length < 4
          choice = psdk_choose("MOVES", labels)
          break unless choice
          if choice >= moves.length
            symbol = psdk_pick("MOVE", :Move)
            psdk_say(_INTL("It already knows that move.")) if symbol && !pokemon.learn_skill(symbol)
            next
          end
          action = psdk_choose(moves[choice].name, ["Replace", "Forget", "Max PP (PP Up)"])
          next unless action
          case action
          when 0
            symbol = psdk_pick("MOVE", :Move)
            pokemon.replace_skill_index(choice, symbol) if symbol
          when 1
            if moves.length <= 1
              psdk_say(_INTL("A Pokemon needs at least one move."))
            else
              pokemon.forget_skill(moves[choice].db_symbol)
            end
          when 2
            skill = moves[choice]
            skill.ppmax = skill.data.pp * 8 / 5
            skill.pp = skill.ppmax
          end
        end
      end

      def psdk_edit_stats(pokemon, prefix, maximum)
        stats = [["HP", "hp"], ["Attack", "atk"], ["Defense", "dfe"], ["Sp. Atk", "ats"], ["Sp. Def", "dfs"], ["Speed", "spd"]]
        loop do
          labels = stats.map { |stat| _INTL("{1}: {2}", stat[0], pokemon.send(prefix + "_" + stat[1])) }
          labels << _INTL("Set all to {1}", maximum) << "Set all to 0"
          choice = psdk_choose(prefix.upcase + "s", labels)
          break unless choice
          if choice < stats.length
            key = prefix + "_" + stats[choice][1]
            pokemon.send(key + "=", psdk_number(stats[choice][0], 0, maximum, pokemon.send(key)))
          else
            value = choice == stats.length ? maximum : 0
            stats.each { |stat| pokemon.send(prefix + "_" + stat[1] + "=", value) }
          end
          psdk_clamp_hp(pokemon)
        end
      end

      def psdk_edit_status(pokemon)
        options = [["Cure", :cure], ["Poison", :status_poison], ["Toxic", :status_toxic], ["Paralysis", :status_paralyze],
                   ["Burn", :status_burn], ["Sleep", :status_sleep], ["Freeze", :status_frozen], ["Set HP", nil]]
        choice = psdk_choose("STATUS", options.map { |option| option[0] })
        return unless choice
        action = options[choice][1]
        return pokemon.hp = psdk_number(_INTL("HP:"), 0, pokemon.max_hp, pokemon.hp) unless action
        action == :cure ? pokemon.cure : pokemon.send(action, true)
      end

      def psdk_hatch(pokemon)
        return psdk_say(_INTL("It is not an egg.")) unless pokemon.respond_to?(:egg?) && pokemon.egg?
        if pokemon.respond_to?(:egg_finish)
          pokemon.step_remaining = 0 if pokemon.respond_to?(:step_remaining=)
          pokemon.egg_finish
        else
          pokemon.step_remaining = 0
        end
        psdk_say(_INTL("The egg hatched."))
      end

      # ---- Pokedex ----------------------------------------------------------
      def psdk_pokedex_menu
        state = psdk_state
        dex = state && state.respond_to?(:pokedex) ? state.pokedex : nil
        return psdk_say(engine_failure_message("access the Pokedex")) unless dex
        choice = psdk_choose("POKEDEX", ["Enable Pokedex", "Enable National Dex", "See all", "Catch all", "Catch one species"])
        return unless choice
        case choice
        when 0 then dex.enable
        when 1
          return psdk_say(unsupported_feature_message("National Dex")) unless dex.respond_to?(:national=)
          dex.national = true
        when 2, 3
          dex.enable
          psdk_entries(:Species).each_with_index do |entry, index|
            dex.mark_seen(entry[1])
            dex.mark_captured(entry[1]) if choice == 3
            Graphics.update if defined?(Graphics) && (index % 50) == 0
          end
        when 4
          symbol = psdk_pick("SPECIES", :Species)
          return unless symbol
          dex.enable
          dex.mark_seen(symbol)
          dex.mark_captured(symbol)
        end
        psdk_say(_INTL("Pokedex updated."))
      rescue StandardError => error
        log_error("PSDK Pokedex", error)
        psdk_say(engine_failure_message("edit the Pokedex"))
      end

      # ---- Items ------------------------------------------------------------
      def menu_item
        menu = [
          battle_menu_entry(:items_add, "Add Item") { psdk_add_item },
          battle_menu_entry(:items_fill_all, "Fill Bag (All)") { item_fill(0) },
          battle_menu_entry(:items_fill_non_key, "Fill Bag (Non-Key)") { item_fill(1) },
          battle_menu_entry(:items_fill_key, "Fill Bag (Key Items)") { item_fill(2) },
          battle_menu_entry(:items_empty, "Empty Bag") { item_empty },
          battle_menu_entry(:items_export_ids, "Export Item IDs") { dump_ids(:Item, "Item_ID_List.txt") }
        ]
        render_dynamic_menu("ITEMS | PSDK", menu)
      end

      def psdk_add_item
        bag = psdk_bag
        return psdk_say(engine_failure_message("access the PSDK bag")) unless bag && bag.respond_to?(:add_item)
        symbol = psdk_pick("ITEMS", :Item)
        return unless symbol
        quantity = psdk_number(_INTL("Quantity:"), 1, 999, 1)
        bag.add_item(symbol, quantity)
        psdk_say(_INTL("Added {1} x{2}.", psdk_entry_label(psdk_record(:data_item, symbol)), quantity))
      rescue StandardError => error
        log_error("PSDK Add Item", error)
        psdk_say(engine_failure_message("add this item"))
      end

      # ---- Player -----------------------------------------------------------
      def menu_player
        menu = [
          battle_menu_entry(:player_quick_summary, "Quick Status") { show_player_summary },
          battle_menu_entry(:player_edit_money, "Edit Money") { psdk_edit_money },
          battle_menu_entry(:player_badges, "Edit Badges") { player_badges },
          battle_menu_entry(:player_gender, "Change Gender") { psdk_toggle_gender },
          battle_menu_entry(:player_name, "Rename Player") { psdk_rename_player },
          battle_menu_entry(:player_trainer_id, "Change Trainer ID") { psdk_edit_trainer_id },
          battle_menu_entry(:player_play_time, "Edit Play Time") { psdk_edit_play_time }
        ]
        render_dynamic_menu(_INTL("PLAYER | {1} | ${2}", player_name_value, player_money_value), menu)
      end

      # badge_obtained? changes signature between releases, so read the array
      # that set_badge writes when it is available.
      def psdk_badge?(trainer, badge, region)
        stored = trainer.respond_to?(:badges) ? trainer.badges : nil
        return stored[(region - 1) * 8 + badge - 1] ? true : false if stored.is_a?(Array)
        trainer.badge_obtained?(badge, region)
      end

      # PSDK badges are numbered 1..8 inside each region.
      def player_badges
        trainer = psdk_trainer
        return psdk_say(engine_failure_message("access PSDK badges")) unless trainer && trainer.respond_to?(:set_badge)
        stored = trainer.respond_to?(:badges) ? trainer.badges.length : 8
        regions = [stored / 8, 1].max
        region = 1
        if regions > 1
          picked = psdk_choose("REGION", (1..regions).map { |number| _INTL("Region {1}", number) })
          return unless picked
          region = picked + 1
        end
        last = -1
        loop do
          labels = ["Give all", "Remove all"]
          (1..8).each { |badge| labels << ((psdk_badge?(trainer, badge, region) ? "[Y] " : "[  ] ") + _INTL("Badge {1}", badge)) }
          choice = psdk_choose("BADGES", labels, last)
          break unless choice
          last = choice
          if choice < 2
            (1..8).each { |badge| trainer.set_badge(badge, region, choice == 0) }
          else
            badge = choice - 1
            trainer.set_badge(badge, region, !psdk_badge?(trainer, badge, region))
          end
        end
      end

      # ---- World ------------------------------------------------------------
      def menu_engine
        menu = [
          battle_menu_entry(:engine_quick_status, "Quick Status") { show_engine_status },
          battle_menu_entry(:engine_field_effects, "Field Effects") { engine_field_effects },
          battle_menu_entry(:psdk_wild_battle, "Start Wild Battle") { psdk_wild_battle },
          battle_menu_entry(:psdk_warp, "Warp to Map") { psdk_warp },
          battle_menu_entry(:psdk_switches, "Game Switches") { psdk_switches },
          battle_menu_entry(:psdk_variables, "Game Variables") { psdk_variables },
          battle_menu_entry(:psdk_repel, "Repel Steps") { psdk_repel },
          battle_menu_entry(:engine_refresh_map, "Refresh Map") { engine_refresh_map },
          battle_menu_entry(:engine_wtw, "Walk Through Walls") { toggle_wtw },
          battle_menu_entry(:engine_open_pc, "Open PC") { open_pc_menu },
          battle_menu_entry(:engine_native_debug_only, "Enable Native Debug Only") { psdk_enable_native_debug_only }
        ]
        render_dynamic_menu("ENGINE | PSDK", menu)
      end

      def psdk_wild_battle
        state = psdk_state
        wild = state && state.respond_to?(:wild_battle) ? state.wild_battle : nil
        return psdk_say(unsupported_feature_message("PSDK wild battle")) unless wild && wild.respond_to?(:start_battle)
        return psdk_say(_INTL("The party is empty.")) if psdk_party.empty?
        symbol = psdk_pick("SPECIES", :Species)
        return unless symbol
        level = psdk_number(_INTL("Level:"), 1, 100, 5)
        @close_menu_stack_requested = true
        wild.start_battle(psdk_new_pokemon(symbol, level))
      rescue StandardError => error
        log_error("PSDK Wild Battle", error)
        psdk_say(engine_failure_message("start the battle"))
      end

      def psdk_warp
        return psdk_say(unsupported_feature_message("PSDK warp")) unless defined?($game_temp) && $game_temp && defined?($game_map) && $game_map
        map_id = psdk_number(_INTL("Map ID:"), 1, 9999, $game_map.map_id)
        x = psdk_number(_INTL("X:"), 0, 999, $game_player.x)
        y = psdk_number(_INTL("Y:"), 0, 999, $game_player.y)
        return unless Kernel.pbConfirmMessage(_INTL("Warp to map {1} ({2}, {3})?", map_id, x, y))
        unless File.file?(sprintf("Data/Map%03d.rxdata", map_id))
          return unless Kernel.pbConfirmMessage(_INTL("Map file not found loose (it may be packed). Warp anyway?"))
        end
        $game_temp.player_new_map_id = map_id
        $game_temp.player_new_x = x
        $game_temp.player_new_y = y
        $game_temp.player_new_direction = 2
        $game_temp.player_transferring = true
        @close_menu_stack_requested = true
      end

      def psdk_switches
        return unless defined?($game_switches) && $game_switches
        id = 1
        loop do
          id = psdk_number(_INTL("Switch ID (0 to leave):"), 0, 9999, id)
          break if id <= 0
          value = $game_switches[id] ? true : false
          next unless Kernel.pbConfirmMessage(_INTL("Switch {1} is {2}. Toggle it?", id, value ? "ON" : "OFF"))
          $game_switches[id] = !value
          $game_map.need_refresh = true if defined?($game_map) && $game_map
        end
      end

      def psdk_variables
        return unless defined?($game_variables) && $game_variables
        id = 1
        loop do
          id = psdk_number(_INTL("Variable ID (0 to leave):"), 0, 9999, id)
          break if id <= 0
          value = $game_variables[id]
          next unless Kernel.pbConfirmMessage(_INTL("Variable {1} = {2}. Change it?", id, value.to_s))
          unless value.nil? || value.is_a?(Integer)
            psdk_say(_INTL("This variable does not hold a number."))
            next
          end
          $game_variables[id] = psdk_number(_INTL("New value:"), 0, 99_999_999, value.to_i)
          $game_map.need_refresh = true if defined?($game_map) && $game_map
        end
      end

      def psdk_repel
        state = psdk_state
        return psdk_say(unsupported_feature_message("PSDK repel")) unless state && state.respond_to?(:repel_count=)
        state.repel_count = psdk_number(_INTL("Repel steps:"), 0, 999_999, state.repel_count)
      end

      def menu_extras
        menu = [
          battle_menu_entry(:remove_device_from_save, "Remove Device From Save") { psdk_remove_device_from_save },
          battle_menu_entry(:compatibility_report, "Compatibility Report") { show_compatibility_report },
          battle_menu_entry(:diagnostics_report, "Diagnostics Report") { show_diagnostics },
          battle_menu_entry(:test_all, "Test PSDK Integration") { run_test_all },
          battle_menu_entry(:engine_compatibility_report, "Engine Report") { show_engine_report },
          battle_menu_entry(:mobile_open_help, "PokeDebug Device Help") { show_joiplay_help }
        ]
        render_dynamic_menu("EXTRAS | PSDK", menu)
      end

      def psdk_remove_device_from_save
        removed = remove_pokedebug_device!
        if removed
          Kernel.pbMessage("The runtime item is no longer in the Bag. Save the game once before uninstalling PokeDebug or moving this save.")
        else
          Kernel.pbMessage(engine_failure_message("remove the PokeDebug Device"))
        end
        removed
      end

      def psdk_edit_money
        state = psdk_state
        return Kernel.pbMessage(engine_failure_message("access player money")) unless state && state.respond_to?(:money=)
        params = ChooseNumberParams.new
        params.setRange(0, 9_999_999)
        params.setInitialValue(state.respond_to?(:money) ? state.money.to_i : 0)
        value = Kernel.pbMessageChooseNumber(_INTL("Set the player's money."), params)
        state.money = value.to_i
        Kernel.pbMessage(_INTL("Money was set to ${1}.", state.money))
      end




      def psdk_toggle_gender
        trainer = psdk_trainer
        return Kernel.pbMessage(engine_failure_message("access the PSDK trainer")) unless trainer
        current = trainer.respond_to?(:playing_girl) ? !!trainer.playing_girl : false
        if trainer.respond_to?(:define_gender)
          trainer.define_gender(!current)
        elsif trainer.respond_to?(:playing_girl=)
          trainer.playing_girl = !current
        else
          return Kernel.pbMessage(unsupported_feature_message("PSDK trainer gender"))
        end
        $game_player.refresh if defined?($game_player) && $game_player && $game_player.respond_to?(:refresh)
        Kernel.pbMessage(_INTL("Player gender changed."))
      end

      def psdk_rename_player
        trainer = psdk_trainer
        return Kernel.pbMessage(engine_failure_message("access the PSDK trainer")) unless trainer && trainer.respond_to?(:name=)
        name = set_name_via_ui(trainer.respond_to?(:name) ? trainer.name.to_s : "")
        return if !name || name.to_s.strip == ""
        trainer.name = name.to_s.strip
        Kernel.pbMessage(_INTL("The player's name was changed to {1}.", trainer.name))
      end

      def psdk_edit_trainer_id
        trainer = psdk_trainer
        return Kernel.pbMessage(engine_failure_message("access the PSDK trainer")) unless trainer
        params = ChooseNumberParams.new
        params.setRange(0, 999_999_999)
        params.setInitialValue(trainer.respond_to?(:id) ? trainer.id.to_i : 0)
        value = Kernel.pbMessageChooseNumber(_INTL("New ID:"), params).to_i
        if trainer.respond_to?(:playing_girl) && trainer.playing_girl && trainer.respond_to?(:id_girl=)
          trainer.id_girl = value
        elsif trainer.respond_to?(:id_boy=)
          trainer.id_boy = value
        elsif trainer.respond_to?(:id=)
          trainer.id = value
        else
          return Kernel.pbMessage(unsupported_feature_message("PSDK trainer ID"))
        end
        Kernel.pbMessage(_INTL("Trainer ID was changed to {1}.", value))
      end

      def psdk_edit_play_time
        trainer = psdk_trainer
        return Kernel.pbMessage(engine_failure_message("access play time")) unless trainer && trainer.respond_to?(:play_time=)
        params = ChooseNumberParams.new
        params.setRange(0, 9_999_999)
        params.setInitialValue(trainer.respond_to?(:play_time) ? trainer.play_time.to_i : 0)
        seconds = Kernel.pbMessageChooseNumber(_INTL("Play time in seconds:"), params).to_i
        trainer.play_time = seconds
        Kernel.pbMessage(_INTL("Play time was updated."))
      end

      def menu_party
        party = player_party
        return Kernel.pbMessage(_INTL("Party is empty! Add a Pokemon first.")) if party.empty?
        loop do
          commands = party.map { |pokemon| pokemon_party_label(pokemon) }
          commands << menu_back_label
          choice = Kernel.pbMessage("PARTY", commands, -1)
          break if choice < 0 || choice >= party.length
          psdk_party_pokemon_menu(party[choice], choice)
        end
      end

    end
  end
end

# Apply the persistent native-debug-only choice as soon as the PSDK adapter is
# loaded. The flag lives with the plugin, never inside the player's save.
if DeveloperMenu::PSDKCompat.native_debug_only?
  $DEBUG = true
  DeveloperMenu.remove_pokedebug_device! if DeveloperMenu.respond_to?(:remove_pokedebug_device!)
end
