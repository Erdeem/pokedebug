

begin

  # Hash rockets keep this file parseable by RGSS1/Ruby 1.8 games.

  _gm_env = {

    :rgss => defined?(RGSS_VERSION) ? RGSS_VERSION : (defined?(RUBY_VERSION) ? RUBY_VERSION : "unknown"),

    :graphics => defined?(Graphics) ? true : false,

    :input => defined?(Input) ? true : false,

    :win32 => defined?(Win32API) ? true : false,

    :fiddle => defined?(Fiddle) ? true : false

  }

  if ::DeveloperMenu.respond_to?(:write_developer_log)

    ::DeveloperMenu.write_developer_log("core", "Boot Environment", _gm_env.inspect)

  end

rescue

end



::DeveloperMenu.initialize_variables if ::DeveloperMenu.walk_through_walls.nil?





module ::DeveloperMenu

  module GMInputTriggerPatch

    def trigger?(*args, &block)

      return true if args.first == :__pokedebug_probe__

      return super(*args, &block) if $_gm_checking_trigger

      $_gm_checking_trigger = true

      begin

        current_frame = begin

          Graphics.frame_count

        rescue

          nil

        end

        if current_frame.nil? || !defined?($_gm_last_input_update_frame) || $_gm_last_input_update_frame != current_frame

          $_gm_last_input_update_frame = current_frame

          begin

            ::DeveloperMenu.on_input_update

          rescue => e

            if ::DeveloperMenu.respond_to?(:throttled_log_error)

              ::DeveloperMenu.throttled_log_error("Input.trigger? hook", e, 2)

            elsif ::DeveloperMenu.respond_to?(:log_error)

              ::DeveloperMenu.log_error("Input.trigger? hook", e)

            end

          end

        end

        if current_frame.nil? || !defined?($_gm_last_map_update_frame) || $_gm_last_map_update_frame != current_frame

          $_gm_last_map_update_frame = current_frame

          if current_frame.nil? || (current_frame % 2) == 0

            begin

              ::DeveloperMenu.on_map_update

            rescue => e

              if ::DeveloperMenu.respond_to?(:throttled_log_error)

                ::DeveloperMenu.throttled_log_error("Input.trigger? map hook", e, 2)

              elsif ::DeveloperMenu.respond_to?(:log_error)

                ::DeveloperMenu.log_error("Input.trigger? map hook", e)

              end

            end

          end

        end

      ensure

        $_gm_checking_trigger = false

      end

      super(*args, &block)

    end



    def press?(*args, &block)

      return true if args.first == :__pokedebug_press_probe__

      return super(*args, &block) if $_gm_checking_trigger

      $_gm_checking_trigger = true

      begin

        current_frame = begin

          Graphics.frame_count

        rescue

          nil

        end

        if current_frame.nil? || !defined?($_gm_last_input_update_frame) || $_gm_last_input_update_frame != current_frame

          $_gm_last_input_update_frame = current_frame

          begin

            ::DeveloperMenu.on_input_update

          rescue => e

            if ::DeveloperMenu.respond_to?(:throttled_log_error)

              ::DeveloperMenu.throttled_log_error("Input.press? hook", e, 2)

            elsif ::DeveloperMenu.respond_to?(:log_error)

              ::DeveloperMenu.log_error("Input.press? hook", e)

            end

          end

        end

        if current_frame.nil? || !defined?($_gm_last_map_update_frame) || $_gm_last_map_update_frame != current_frame

          $_gm_last_map_update_frame = current_frame

          if current_frame.nil? || (current_frame % 2) == 0

            begin

              ::DeveloperMenu.on_map_update

            rescue => e

              if ::DeveloperMenu.respond_to?(:throttled_log_error)

                ::DeveloperMenu.throttled_log_error("Input.press? map hook", e, 2)

              elsif ::DeveloperMenu.respond_to?(:log_error)

                ::DeveloperMenu.log_error("Input.press? map hook", e)

              end

            end

          end

        end

      ensure

        $_gm_checking_trigger = false

      end

      super(*args, &block)

    end

  end

end



class << ::DeveloperMenu

  def run_legacy_input_hooks(context_name)

    return if $_gm_checking_trigger

    $_gm_checking_trigger = true

    begin

      current_frame = begin Graphics.frame_count; rescue; nil; end

      if current_frame.nil? || !defined?($_gm_last_input_update_frame) || $_gm_last_input_update_frame != current_frame

        $_gm_last_input_update_frame = current_frame

        begin

          on_input_update

        rescue => e

          throttled_log_error("#{context_name} hook", e, 2) if respond_to?(:throttled_log_error)

        end

      end

      if current_frame.nil? || !defined?($_gm_last_map_update_frame) || $_gm_last_map_update_frame != current_frame

        $_gm_last_map_update_frame = current_frame

        if current_frame.nil? || (current_frame % 2) == 0

          begin

            on_map_update

          rescue => e

            throttled_log_error("#{context_name} map hook", e, 2) if respond_to?(:throttled_log_error)

          end

        end

      end

    ensure

      $_gm_checking_trigger = false

    end

  end



end



module ::DeveloperMenu

  module GMSceneMapHeartbeatPatch

    def update(*args, &block)

      begin

        ::DeveloperMenu.on_graphics_hotkey_heartbeat

      rescue => e

        ::DeveloperMenu.throttled_log_error("Scene_Map heartbeat hook", e, 2) if ::DeveloperMenu.respond_to?(:throttled_log_error)

      end

      super(*args, &block)

    end

  end

end



class << ::DeveloperMenu

  def install_modern_input_hooks!

    return false unless defined?(Input)

    input_eigenclass = class << Input; self; end

    if input_eigenclass.respond_to?(:prepend)

      unless input_eigenclass.ancestors.include?(::DeveloperMenu::GMInputTriggerPatch)

        input_eigenclass.send(:prepend, ::DeveloperMenu::GMInputTriggerPatch)

      end

      unless @modern_input_hook_logged

        write_developer_log("input", "Input Hook", "Installed trigger/press hooks (modern prepend)") if respond_to?(:write_developer_log)

        @modern_input_hook_logged = true

      end

      return true

    end

    install_legacy_input_hooks!

  rescue => e

    log_error("Install Modern Input Hooks", e) if respond_to?(:log_error)

    false

  end



  def install_legacy_input_hooks!

    return false unless defined?(Input)

    return true if Input.respond_to?(:trigger?) && (Input.trigger?(:__pokedebug_probe__) rescue false) == true



    input_eigenclass = class << Input; self; end

    @legacy_input_hook_version = (@legacy_input_hook_version || 0) + 1

    orig_trigger = :"_gm_orig_trigger_v#{@legacy_input_hook_version}"

    orig_press = :"_gm_orig_press_v#{@legacy_input_hook_version}"



    if Input.respond_to?(:trigger?)

      input_eigenclass.send(:alias_method, orig_trigger, :trigger?)

      input_eigenclass.send(:alias_method, :_gm_orig_trigger_legacy, :trigger?) unless input_eigenclass.method_defined?(:_gm_orig_trigger_legacy)

      input_eigenclass.class_eval <<-RUBY, __FILE__, __LINE__ + 1

        def trigger?(*args, &block)

          return true if args.first == :__pokedebug_probe__

          if $_gm_checking_trigger

            return block_given? ? #{orig_trigger}(*args, &block) : #{orig_trigger}(*args)

          end

          ::DeveloperMenu.run_legacy_input_hooks("Input.trigger?")

          block_given? ? #{orig_trigger}(*args, &block) : #{orig_trigger}(*args)

        end

      RUBY

    end



    if Input.respond_to?(:press?)

      input_eigenclass.send(:alias_method, orig_press, :press?)

      input_eigenclass.send(:alias_method, :_gm_orig_press_legacy, :press?) unless input_eigenclass.method_defined?(:_gm_orig_press_legacy)

      input_eigenclass.class_eval <<-RUBY, __FILE__, __LINE__ + 1

        def press?(*args, &block)

          return true if args.first == :__pokedebug_press_probe__

          if $_gm_checking_trigger

            return block_given? ? #{orig_press}(*args, &block) : #{orig_press}(*args)

          end

          ::DeveloperMenu.run_legacy_input_hooks("Input.press?")

          block_given? ? #{orig_press}(*args, &block) : #{orig_press}(*args)

        end

      RUBY

    end



    write_developer_log("input", "Input Hook", "Installed legacy trigger/press hooks (v#{@legacy_input_hook_version})") if respond_to?(:write_developer_log)

    true

  rescue => e

    log_error("Install Legacy Input Hooks", e) if respond_to?(:log_error)

    false

  end



  def install_input_hooks!

    install_modern_input_hooks!

  end



  def install_scene_map_heartbeat_hook!

    return false unless defined?(Scene_Map)

    if Scene_Map.respond_to?(:prepend, true)

      unless Scene_Map.ancestors.include?(::DeveloperMenu::GMSceneMapHeartbeatPatch)

        Scene_Map.send(:prepend, ::DeveloperMenu::GMSceneMapHeartbeatPatch)

        write_developer_log("input", "Scene Map Hook", "Installed independent heartbeat (modern prepend)") if respond_to?(:write_developer_log)

      end

      return true

    end

    unless Scene_Map.method_defined?(:_pokedebug_orig_update_heartbeat)

      Scene_Map.class_eval do

        alias_method :_pokedebug_orig_update_heartbeat, :update

        def update(*args, &block)

          begin

            ::DeveloperMenu.on_graphics_hotkey_heartbeat

          rescue => e

            ::DeveloperMenu.throttled_log_error("Scene_Map heartbeat hook", e, 2) if ::DeveloperMenu.respond_to?(:throttled_log_error)

          end

          if block_given? 

            _pokedebug_orig_update_heartbeat(*args, &block)

          else

            _pokedebug_orig_update_heartbeat(*args)

          end

        end

      end

      write_developer_log("input", "Scene Map Hook", "Installed independent heartbeat (legacy alias)") if respond_to?(:write_developer_log)

    end

    true

  rescue => e

    throttled_log_error("Install Scene_Map Heartbeat Hook", e, 2) if respond_to?(:throttled_log_error)

    false

  end



  def install_graphics_heartbeat_hook!

    return false unless defined?(Graphics) && Graphics.respond_to?(:update)

    graphics_eigenclass = class << Graphics; self; end

    return true if graphics_eigenclass.method_defined?(:_pokedebug_orig_graphics_update)



    graphics_eigenclass.class_eval do

      alias_method :_pokedebug_orig_graphics_update, :update

      def update(*args, &block)

        begin

          ::DeveloperMenu.on_graphics_frame_heartbeat if defined?(::DeveloperMenu) && ::DeveloperMenu.respond_to?(:on_graphics_frame_heartbeat)

        rescue => e

          ::DeveloperMenu.throttled_log_error("Graphics update heartbeat", e, 2) if defined?(::DeveloperMenu) && ::DeveloperMenu.respond_to?(:throttled_log_error)

        end

        if block_given?

          _pokedebug_orig_graphics_update(*args, &block)

        else

          _pokedebug_orig_graphics_update(*args)

        end

      end

    end

    write_developer_log("input", "Graphics Hook", "Installed Graphics.update heartbeat") if respond_to?(:write_developer_log)

    true

  rescue => e

    throttled_log_error("Install Graphics Heartbeat Hook", e, 2) if respond_to?(:throttled_log_error)

    false

  end

end



begin

  if defined?(TracePoint)

    $pokedebug_trace_call_events = 0

    $pokedebug_scene_map_boot_trace = TracePoint.new(:call) do |trace|

      $pokedebug_trace_call_events = $pokedebug_trace_call_events.to_i + 1

      if $pokedebug_trace_call_events > 2_000_000

        begin; $pokedebug_scene_map_boot_trace.disable; rescue => _e; end

        next

      end

      next unless defined?(Scene_Map)

      next unless trace.method_id == :update

      next unless trace.self.is_a?(Scene_Map)



      # Scene_Map being defined is not a sufficient load barrier. Some games

      # define it before late plugins alias Input.trigger?/press? (Solar

      # Eclipse's "Set the Controls Screen" is one example). If PokeDebug is

      # prepended before such an alias, the plugin can capture our wrapper as

      # its old method and create plugin -> PokeDebug -> plugin recursion.

      # The first real Scene_Map#update call happens after script/plugin load,

      # so both prepend hooks can be placed safely around the final chains.

      input_hook_ready = ::DeveloperMenu.install_modern_input_hooks!

      scene_hook_ready = ::DeveloperMenu.install_scene_map_heartbeat_hook!

      if input_hook_ready && scene_hook_ready

        begin; $pokedebug_scene_map_boot_trace.disable; rescue => _e; end

      end

    end

    $pokedebug_scene_map_boot_trace.enable

  end

rescue => e

  ::DeveloperMenu.throttled_log_error("Scene_Map Hook Trace", e, 2) if ::DeveloperMenu.respond_to?(:throttled_log_error)

end



# RGSS games load the external PokeDebug bootstrap from Main immediately before

# PluginManager.runPlugins. Installing a prepend hook at that point is too early:

# a later plugin may alias Input.press? to the prepended method and create a

# PokeDebug -> plugin -> PokeDebug recursion. Defer until the plugin chain is

# complete, then place PokeDebug safely around it.

_gm_defer_modern_input_hooks = false

if defined?(PluginManager) && PluginManager.respond_to?(:runPlugins)

  plugin_manager_eigenclass = class << PluginManager; self; end

  unless plugin_manager_eigenclass.method_defined?(:_gm_run_plugins_before_input_hooks)

    plugin_manager_eigenclass.send(:alias_method, :_gm_run_plugins_before_input_hooks, :runPlugins)

    # Ruby 1.8.1 cannot parse an explicit &block parameter in a block passed

    # to define_method. PluginManager.runPlugins doesn't consume a caller

    # block, so keep only the splatted arguments for legacy RGSS runtimes.

    plugin_manager_eigenclass.send(:define_method, :runPlugins, proc do |*args|

      result = _gm_run_plugins_before_input_hooks(*args)

      ::DeveloperMenu.install_modern_input_hooks!

      result

    end)

  end

  _gm_defer_modern_input_hooks = true

end



if defined?(Input)

  input_eigenclass = class << Input; self; end

  if input_eigenclass.respond_to?(:prepend)

    if !_gm_defer_modern_input_hooks && ::DeveloperMenu.respond_to?(:write_developer_log)

      ::DeveloperMenu.write_developer_log("input", "Input Hook", "Deferred until the first real Scene_Map update")

    end

  else

    ::DeveloperMenu.install_legacy_input_hooks! if ::DeveloperMenu.respond_to?(:install_legacy_input_hooks!)

  end

end



::DeveloperMenu.install_graphics_heartbeat_hook! if ::DeveloperMenu.respond_to?(:install_graphics_heartbeat_hook!)

::DeveloperMenu.install_scene_map_heartbeat_hook! if defined?(Scene_Map) && ::DeveloperMenu.respond_to?(:install_scene_map_heartbeat_hook!)



# ===============================================================================

# ENGINE MONKEY PATCHES (For Extras Category)

# ===============================================================================



class << ::DeveloperMenu

  def player_pokemon_count

    return $player.pokemon_count if defined?($player) && $player && $player.respond_to?(:pokemon_count)

    party = player_party

    return party.length if party

    0

  rescue

    0

  end



  def player_able_pokemon_count

    return $player.able_pokemon_count if defined?($player) && $player && $player.respond_to?(:able_pokemon_count)

    party = player_party

    return 0 unless party

    party.count do |pkmn|

      next false if pkmn.nil?

      if pkmn.respond_to?(:able?)

        pkmn.able?

      else

        hp = pkmn.respond_to?(:hp) ? pkmn.hp.to_i : 0

        hp > 0

      end

    end

  rescue

    0

  end



  def no_battles_active?

    no_wild_battles_active? || no_trainer_battles_active?

  rescue

    false

  end



  def no_battle_result_value(trainer_battle = false)

    able_count = player_able_pokemon_count

    return 0 if trainer_battle && able_count <= 0

    1

  rescue

    1

  end



  def no_battle_result(*args)

    trainer_battle = !!args.last if args.length > 0 && (args.last == true || args.last == false)

    no_battle_result_value(trainer_battle)

  rescue

    1

  end



  def no_battle_skip_messages!(trainer_battle = false, debug_style = true)

    current_frame = begin

      Graphics.frame_count

    rescue

      nil

    end

    return false if !current_frame.nil? && defined?(@last_no_battle_message_frame) && @last_no_battle_message_frame == current_frame

    @last_no_battle_message_frame = current_frame

    if !trainer_battle && player_pokemon_count > 0

      safe_text_message("SKIPPING BATTLE...", "Wild Battle Skip Message")

    elsif trainer_battle && debug_style

      safe_text_message("SKIPPING BATTLE...", "Trainer Battle Skip Message")

    end

    safe_text_message("AFTER WINNING...", "Trainer Battle Victory Message") if trainer_battle && player_able_pokemon_count > 0

    true

  rescue => e

    log_error("No Battle Skip Messages", e)

    false

  end



  def clear_battle_runtime_flags!

    begin

      $PokemonGlobal.nextBattleBGM = nil if defined?($PokemonGlobal) && $PokemonGlobal && $PokemonGlobal.respond_to?(:nextBattleBGM=)

    rescue

    end

    begin

      $PokemonGlobal.nextBattleVictoryBGM = nil if defined?($PokemonGlobal) && $PokemonGlobal && $PokemonGlobal.respond_to?(:nextBattleVictoryBGM=)

    rescue

    end

    begin

      $PokemonGlobal.nextBattleCaptureME = nil if defined?($PokemonGlobal) && $PokemonGlobal && $PokemonGlobal.respond_to?(:nextBattleCaptureME=)

    rescue

    end

    begin

      $PokemonGlobal.nextBattleBack = nil if defined?($PokemonGlobal) && $PokemonGlobal && $PokemonGlobal.respond_to?(:nextBattleBack=)

    rescue

    end

    begin

      $PokemonTemp.waitingTrainer = nil if defined?($PokemonTemp) && $PokemonTemp && $PokemonTemp.respond_to?(:waitingTrainer=)

    rescue

    end

    begin

      $game_temp.in_battle = false if defined?($game_temp) && $game_temp && $game_temp.respond_to?(:in_battle=)

    rescue

    end

    begin

      $PokemonGlobal.battling = false if defined?($PokemonGlobal) && $PokemonGlobal && $PokemonGlobal.respond_to?(:battling=)

    rescue

    end

    begin

      $game_temp.clear_battle_rules if defined?($game_temp) && $game_temp && $game_temp.respond_to?(:clear_battle_rules)

    rescue

    end

    begin

      if defined?($game_temp) && $game_temp && $game_temp.respond_to?(:memorized_bgm) && $game_temp.memorized_bgm && defined?($game_system) && $game_system

        $game_system.bgm_pause if $game_system.respond_to?(:bgm_pause)

        if $game_system.respond_to?(:bgm_position=) && $game_temp.respond_to?(:memorized_bgm_position)

          $game_system.bgm_position = $game_temp.memorized_bgm_position

        end

        $game_system.bgm_resume($game_temp.memorized_bgm) if $game_system.respond_to?(:bgm_resume)

      end

    rescue

    end

    begin

      $game_temp.memorized_bgm = nil if defined?($game_temp) && $game_temp && $game_temp.respond_to?(:memorized_bgm=)

      $game_temp.memorized_bgm_position = 0 if defined?($game_temp) && $game_temp && $game_temp.respond_to?(:memorized_bgm_position=)

    rescue

    end

    begin

      $PokemonEncounters.reset_step_count if defined?($PokemonEncounters) && $PokemonEncounters && $PokemonEncounters.respond_to?(:reset_step_count)

    rescue

    end

    true

  rescue

    true

  end



  def no_wild_battle_skip!(*args)

    outcome = no_battle_result_value(false)

    no_battle_skip_messages!(false, true)

    clear_battle_runtime_flags!

    begin

      pbSet(1, outcome) if defined?(pbSet)

    rescue

    end

    outcome

  rescue

    1

  end



  def no_trainer_battle_skip!(*args)

    outcome = no_battle_result_value(true)

    no_battle_skip_messages!(true, true)

    clear_battle_runtime_flags!

    begin

      pbSet(1, outcome) if defined?(pbSet)

    rescue

    end

    outcome

  rescue

    1

  end



  def core_style_skip_battle!(trainer_battle = false)

    if defined?(BattleCreationHelperMethods)

      helper = BattleCreationHelperMethods

      if helper.respond_to?(:skip_battle)

        outcome_var = begin

          if defined?($game_temp) && $game_temp && $game_temp.respond_to?(:battle_rules)

            $game_temp.battle_rules["outcomeVar"] || 1

          else

            1

          end

        rescue

          1

        end

        return helper.skip_battle(outcome_var, trainer_battle)

      end

    end

    trainer_battle ? no_trainer_battle_skip! : no_wild_battle_skip!

  rescue => e

    log_error("Core Style Skip Battle", e)

    trainer_battle ? no_trainer_battle_skip! : no_wild_battle_skip!

  end



  def patch_no_battle_global_method!(method_name, alias_name, mode = :wild, &result_block)

    return false unless ::DeveloperMenu.module_has_method?(Object, method_name) || ::DeveloperMenu.module_has_method?(Kernel, method_name)

    return false if ::DeveloperMenu.module_has_method?(Object, alias_name) || ::DeveloperMenu.module_has_method?(Kernel, alias_name)

    Object.send(:alias_method, alias_name, method_name)

    Object.send(:define_method, method_name) do |*args|

      active = (mode == :trainer) ? ::DeveloperMenu.no_trainer_battles_active? : ::DeveloperMenu.no_wild_battles_active?

      if active

        return result_block.call(*args) if result_block

        fallback = (mode == :trainer) ? ::DeveloperMenu.no_trainer_battle_skip!(*args) : ::DeveloperMenu.no_wild_battle_skip!(*args)

        return fallback

      end

      send(alias_name, *args)

    end

    true

  rescue => e

    ::DeveloperMenu.log_error("Patch Global No Battle #{method_name}", e) if ::DeveloperMenu.respond_to?(:log_error)

    false

  end



  def patch_no_battle_owner_method!(owner, method_name, alias_name, mode = :wild, &result_block)

    return false unless owner

    return false unless ::DeveloperMenu.make_alias(alias_name, method_name, owner)

    owner.module_eval do

      define_method(method_name) do |*args|

        active = (mode == :trainer) ? ::DeveloperMenu.no_trainer_battles_active? : ::DeveloperMenu.no_wild_battles_active?

        if active

          return result_block.call(*args) if result_block

          fallback = (mode == :trainer) ? ::DeveloperMenu.no_trainer_battle_skip!(*args) : ::DeveloperMenu.no_wild_battle_skip!(*args)

          return fallback

        end

        send(alias_name, *args)

      end

      ruby2_keywords(method_name) if respond_to?(:ruby2_keywords, true)

    end

    true

  rescue => e

    ::DeveloperMenu.log_error("Patch Owner No Battle #{method_name}", e) if ::DeveloperMenu.respond_to?(:log_error)

    false

  end



  def patch_no_battle_owner_method_dynamic!(owner, method_name, mode = :wild, &result_block)

    return false unless owner

    alias_name = "_gm_orig_#{method_name}_dev_#{owner.object_id}".to_sym

    patch_no_battle_owner_method!(owner, method_name, alias_name, mode, &result_block)

  rescue => e

    ::DeveloperMenu.log_error("Patch Dynamic Owner No Battle #{method_name}", e) if ::DeveloperMenu.respond_to?(:log_error)

    false

  end



  def patch_no_battle_singleton_method_dynamic!(object, method_name, mode = :wild, &result_block)

    return false unless object

    eigenclass = ::DeveloperMenu.safe_singleton_class(object)

    return false unless eigenclass

    return false unless ::DeveloperMenu.module_has_method?(eigenclass, method_name)

    alias_name = "_gm_orig_#{method_name}_singleton_dev_#{object.object_id}".to_sym

    return false unless ::DeveloperMenu.make_singleton_alias(object, alias_name, method_name)

    eigenclass.class_eval do

      define_method(method_name) do |*args|

        active = (mode == :trainer) ? ::DeveloperMenu.no_trainer_battles_active? : ::DeveloperMenu.no_wild_battles_active?

        if active

          return result_block.call(*args) if result_block

          fallback = (mode == :trainer) ? ::DeveloperMenu.no_trainer_battle_skip!(*args) : ::DeveloperMenu.no_wild_battle_skip!(*args)

          return fallback

        end

        send(alias_name, *args)

      end

      ruby2_keywords(method_name) if respond_to?(:ruby2_keywords, true)

    end

    true

  rescue => e

    ::DeveloperMenu.log_error("Patch Singleton No Battle #{method_name}", e) if ::DeveloperMenu.respond_to?(:log_error)

    false

  end



  def all_module_owners_with_method(method_name)

    owners = []

    # ObjectSpace + full method-table inspection stalls the render thread on

    # Ruby 1.8.1 (Pokemon Uranium). Legacy Essentials exposes the battle entry

    # points through Object/Kernel and the explicit classes patched below, so

    # the global discovery pass is unnecessary there.

    if defined?(RUBY_VERSION) && RUBY_VERSION.to_s.index("1.8") == 0

      return owners

    end

    ObjectSpace.each_object(Module) do |owner|

      next unless owner

      next if owner == ::DeveloperMenu

      next unless ::DeveloperMenu.module_has_method?(owner, method_name)

      owners << owner

    end

    owners.uniq

  rescue => e

    ::DeveloperMenu.log_error("All Module Owners With Method #{method_name}", e) if ::DeveloperMenu.respond_to?(:log_error)

    []

  end



  def all_named_modules_matching(*patterns)

    owners = []

    ObjectSpace.each_object(Module) do |owner|

      name = begin

        owner.name.to_s

      rescue

        ""

      end

      next if name.empty?

      next unless patterns.any? { |pattern| name =~ pattern }

      owners << owner

    end

    owners.uniq

  rescue => e

    ::DeveloperMenu.log_error("All Named Modules Matching", e) if ::DeveloperMenu.respond_to?(:log_error)

    []

  end



  def infinite_mega_active?

    !!inf_mega

  rescue

    false

  end



  def clamp_argument_error?(error)

    return false if error.nil?

    error.is_a?(ArgumentError) && error.message.to_s.downcase.include?("min argument must be smaller than max argument")

  rescue

    false

  end



  def ensure_custom_pp_limit_persistence!(force = false)

    current_frame = begin Graphics.frame_count; rescue; nil; end

    if !force && !current_frame.nil? && defined?(@last_custom_pp_sync_frame) &&

       @last_custom_pp_sync_frame && current_frame - @last_custom_pp_sync_frame < 120

      return true

    end

    @last_custom_pp_sync_frame = current_frame

    party = player_party

    return true unless party

    party.each do |pkmn|

      next unless pkmn

      sync_pokemon_custom_pp_limits!(pkmn)

    end

    true

  rescue => e

    throttled_log_error("Custom PP Persistence", e, 5) if respond_to?(:throttled_log_error)

    false

  end



  def apply_custom_pp_limit_patches!

    move_classes = []

    begin

      move_classes << Pokemon.const_get(:Move) if defined?(Pokemon) && Pokemon.const_defined?(:Move)

    rescue

    end

    [:PokemonMove, :PokeBattle_Move].each do |constant_name|

      begin

        klass = Object.const_get(constant_name)

        move_classes << klass if klass.is_a?(Class)

      rescue

      end

    end

    move_classes.compact.uniq.each { |klass| patch_custom_pp_move_class!(klass) }



    pokemon_classes = []

    pokemon_classes << Pokemon if defined?(Pokemon) && Pokemon.is_a?(Class)

    pokemon_classes << PokeBattle_Pokemon if defined?(PokeBattle_Pokemon) && PokeBattle_Pokemon.is_a?(Class)

    pokemon_classes.compact.uniq.each { |klass| patch_custom_pp_heal_class!(klass) }

    ensure_custom_pp_limit_persistence!(true)

    true

  rescue => e

    log_error("Apply Custom PP Limit Patches", e)

    false

  end



  def patch_fast_forward_animation_class!

    return false unless defined?(SpriteAnimation) && SpriteAnimation.is_a?(Class)

    return true if SpriteAnimation.instance_variable_get(:@pokedebug_ff_anim_patched)

    SpriteAnimation.instance_variable_set(:@pokedebug_ff_anim_patched, true)

    if SpriteAnimation.method_defined?(:update_animation) && !SpriteAnimation.method_defined?(:_gm_orig_update_animation_dev)

      SpriteAnimation.class_eval do

        alias_method :_gm_orig_update_animation_dev, :update_animation

        def update_animation

          if @_animation_duration && @_animation_timer_start && @_animation_time_per_frame && @_animation_time_per_frame > 0

            cur_time = defined?(System) && System.respond_to?(:uptime) ? System.uptime : Time.now.to_f

            new_idx = ((cur_time - @_animation_timer_start) / @_animation_time_per_frame).to_i

            if new_idx >= @_animation_duration

              dispose_animation if respond_to?(:dispose_animation)

              return

            end

          end

          _gm_orig_update_animation_dev

        rescue StandardError

          dispose_animation if respond_to?(:dispose_animation)

        end

      end

    end

    true

  rescue StandardError => e

    ::DeveloperMenu.log_error("Patch Fast Forward Animation Class", e) if ::DeveloperMenu.respond_to?(:log_error)

    false

  end

  def apply_runtime_patches!(force = false)

    legacy_rgss1 = defined?(RUBY_VERSION) && RUBY_VERSION.to_s.index("1.8") == 0

    apply_patch_step!("Clamp Compatibility") { apply_clamp_compatibility_patch! }

    apply_patch_step!("Ability Override Persistence") { apply_ability_override_patches! }

    apply_patch_step!("Custom PP Limit Persistence") { apply_custom_pp_limit_patches! }

    if legacy_rgss1

      # Replacing Uranium's old global battle entry points while scripts are

      # still loading terminates RGSS1 without raising a Ruby exception.

      apply_patch_step!("No Battles") { true }

    else

      apply_patch_step!("No Battles") { apply_no_battles_patches! }

    end

    apply_patch_step!("EV Gain") { apply_ev_gain_patches! }

    apply_patch_step!("Infinite Mega") { apply_infinite_mega_patches! }

    @runtime_patches_applied = true

    true

  rescue => e

    log_error("Apply Runtime Patches", e)

    false

  end



  def apply_patch_step!(label)

    return true if runtime_patch_step_applied?(label)

    result = yield

    return false if result == false

    register_runtime_patch_step(label)

    true

  rescue => e

    log_error("Apply Runtime Patch Step #{label}", e)

    false

  end



  def apply_clamp_compatibility_patch!

    return true if defined?($_gm_clamp_patch_applied) && $_gm_clamp_patch_applied

    own_methods = Comparable.instance_methods(false) rescue Comparable.instance_methods

    unless own_methods.map { |entry| entry.to_s }.include?("clamp")

      $_gm_clamp_patch_applied = true

      return true

    end

    begin

      Comparable.instance_method(:clamp)

    rescue

      $_gm_clamp_patch_applied = true

      return true

    end

    Comparable.module_eval do

      unless method_defined?(:_gm_orig_clamp_dev)

        alias_method :_gm_orig_clamp_dev, :clamp

      end



      def clamp(*args)

        _gm_orig_clamp_dev(*args)

      rescue ArgumentError => e

        if args.length == 2

          min_value = args[0]

          max_value = args[1]

          if !min_value.nil? && !max_value.nil? && min_value.respond_to?(:>) && min_value > max_value

            return _gm_orig_clamp_dev(max_value, min_value)

          end

        elsif args.length == 1 && args[0].is_a?(Range)

          range = args[0]

          min_value = range.begin

          max_value = range.end

          if !min_value.nil? && !max_value.nil? && min_value.respond_to?(:>) && min_value > max_value

            swapped = range.exclude_end? ? (max_value...min_value) : (max_value..min_value)

            return _gm_orig_clamp_dev(swapped)

          end

        end

        raise e

      end



      ruby2_keywords(:clamp) if respond_to?(:ruby2_keywords, true)

    end

    $_gm_clamp_patch_applied = true

    true

  rescue => e

    log_error("Apply Clamp Compatibility Patch", e)

    false

  end



  def apply_ability_override_patches!

    [safe_const_get(Object, :Pokemon), safe_const_get(Object, :PokeBattle_Pokemon)].compact.each do |klass|

      patch_pokemon_ability_override_class!(klass)

    end

    battle_module = safe_const_get(Object, :Battle)

    [

      safe_const_get(Object, :PokeBattle_Battler),

      safe_const_get(battle_module, :Battler)

    ].compact.each do |klass|

      patch_battler_ability_override_class!(klass)

    end

    [

      safe_const_get(Object, :PokeBattle_Battle),

      safe_const_get(battle_module, :Battle)

    ].compact.each do |klass|

      patch_battle_ability_and_form_persistence_class!(klass)

    end



    # Suppress Rejuvenation and fangame bug report popups when using Form Override on Megas

    [Kernel, (class << Kernel; self; end), Object, (class << Object; self; end)].each do |target_mod|

      [:print, :p, :puts, :msgbox, :msgbox_p].each do |m|

        orig_name = :"_pokedebug_orig_#{m}_suppress_dev"

        if target_mod.respond_to?(m, true) || target_mod.method_defined?(m) || target_mod.private_method_defined?(m)

          unless target_mod.method_defined?(orig_name) || target_mod.private_method_defined?(orig_name)

            target_mod.class_eval do

              alias_method orig_name, m rescue nil

              define_method(m) do |*args|

                if args.any? { |a| a.to_s.include?("original form was not set") }

                  return true

                end

                send(orig_name, *args) rescue nil

              end

            end

          end

        end

      end

    end



    # Legacy Essentials (e.g. Uranium) only defines singleton Kernel.pbMessage; alias_method would raise NameError.
    if Kernel.respond_to?(:pbMessage) && (Kernel.method_defined?(:pbMessage) || Kernel.private_method_defined?(:pbMessage))

      Kernel.module_eval do

        unless method_defined?(:_pokedebug_orig_pbMessage_suppress_dev)

          alias_method :_pokedebug_orig_pbMessage_suppress_dev, :pbMessage

          def pbMessage(message, *args, &block)

            if message.is_a?(String) && message.include?("original form was not set")

              return true

            end

            _pokedebug_orig_pbMessage_suppress_dev(message, *args, &block)

          end

        end

      end

    end



    true

  rescue => e

    log_error("Apply Ability Override Patches", e)

    false

  end



  def patch_pokemon_ability_override_class!(klass)

    return false unless klass

    return true if klass.instance_variable_get(:@pokedebug_ability_override_patched)

    klass.instance_variable_set(:@pokedebug_ability_override_patched, true)

    make_alias(:_gm_orig_ability_dev, :ability, klass)

    make_alias(:_gm_orig_ability_writer_dev, :ability=, klass)

    make_alias(:_gm_orig_ability_id_dev, :ability_id, klass)

    make_alias(:_gm_orig_ability_id_writer_dev, :ability_id=, klass)

    make_alias(:_gm_orig_ability_index_writer_dev, :ability_index=, klass)

    make_alias(:_gm_orig_abilityIndex_writer_dev, :abilityIndex=, klass)

    make_alias(:_gm_orig_abilityflag_writer_dev, :abilityflag=, klass)

    make_alias(:_gm_orig_setAbility_dev, :setAbility, klass)

    make_alias(:_gm_orig_calc_stats_dev, :calc_stats, klass)

    make_alias(:_gm_orig_calcStats_dev, :calcStats, klass)

    make_alias(:_gm_orig_reset_moves_dev, :reset_moves, klass)

    make_alias(:_gm_orig_pbResetForm_dev, :pbResetForm, klass)

    make_alias(:_gm_orig_resetForm_dev, :resetForm, klass)

    make_alias(:_gm_orig_setForm_dev, :setForm, klass)

    make_alias(:_gm_orig_form_writer_dev, :form=, klass)

    make_alias(:_gm_orig_species_writer_dev, :species=, klass)



    klass.class_eval do

      unless ::DeveloperMenu.module_has_method?(self, :ability=)

        define_method(:ability=) do |value|

          instance_variable_set(:@ability, value)

          if ::DeveloperMenu.pokemon_ability_override_active?(self) && !::DeveloperMenu.applying_pokemon_ability_override?(self)

            ::DeveloperMenu.apply_pokemon_ability_override!(self)

          end

          value

        end

      end



      if ::DeveloperMenu.module_has_method?(self, :ability)

        def ability(*args)

          override = ::DeveloperMenu.pokemon_ability_override_symbol(self)

          if override && !::DeveloperMenu.applying_pokemon_ability_override?(self)

            ::DeveloperMenu.apply_pokemon_ability_override!(self)

            if defined?(GameData) && defined?(GameData::Ability) && GameData::Ability.respond_to?(:try_get)

              data = GameData::Ability.try_get(override)

              return data if data

            end

            if defined?(PBAbilities) && !defined?(GameData)

              numeric = (PBAbilities.const_get(override) rescue nil)

              return numeric if numeric && numeric > 0

              num_override = instance_variable_get(:@__gm_ability_override_num)

              return num_override if num_override && num_override > 0

            end

            return override

          end

          return _gm_orig_ability_dev(*args) if defined?(_gm_orig_ability_dev)

          override

        rescue => e

          ::DeveloperMenu.log_error("Ability Override Getter", e) if ::DeveloperMenu.respond_to?(:log_error)

          return _gm_orig_ability_dev(*args) if defined?(_gm_orig_ability_dev)

          nil

        end

      end



      if ::DeveloperMenu.module_has_method?(self, :ability_id)

        def ability_id(*args)

          override = ::DeveloperMenu.pokemon_ability_override_symbol(self)

          if override && !::DeveloperMenu.applying_pokemon_ability_override?(self)

            ::DeveloperMenu.apply_pokemon_ability_override!(self)

            return override

          end

          return _gm_orig_ability_id_dev(*args) if defined?(_gm_orig_ability_id_dev)

          override

        rescue => e

          ::DeveloperMenu.log_error("Ability Override ability_id", e) if ::DeveloperMenu.respond_to?(:log_error)

          return _gm_orig_ability_id_dev(*args) if defined?(_gm_orig_ability_id_dev)

          nil

        end

      end



      if ::DeveloperMenu.module_has_method?(self, :ability=)

        define_method(:ability=) do |value|

          begin

            result = defined?(_gm_orig_ability_writer_dev) ? _gm_orig_ability_writer_dev(value) : value

            if ::DeveloperMenu.pokemon_ability_override_active?(self) && !::DeveloperMenu.applying_pokemon_ability_override?(self)

              ::DeveloperMenu.apply_pokemon_ability_override!(self)

            end

            result

          rescue => e

            ::DeveloperMenu.log_error("Ability Override ability=", e) if ::DeveloperMenu.respond_to?(:log_error)

            raise e

          end

        end

      end



      [

        [:ability_id=, :_gm_orig_ability_id_writer_dev],

        [:ability_index=, :_gm_orig_ability_index_writer_dev],

        [:abilityIndex=, :_gm_orig_abilityIndex_writer_dev],

        [:abilityflag=, :_gm_orig_abilityflag_writer_dev],

        [:reset_moves, :_gm_orig_reset_moves_dev],

        [:pbResetForm, :_gm_orig_pbResetForm_dev],

        [:resetForm, :_gm_orig_resetForm_dev]

      ].each do |method_name, alias_name|

        next unless ::DeveloperMenu.module_has_method?(self, method_name)

        define_method(method_name) do |*args|

          begin

            result = respond_to?(alias_name, true) ? send(alias_name, *args) : nil

            if ::DeveloperMenu.pokemon_ability_override_active?(self) && !::DeveloperMenu.applying_pokemon_ability_override?(self)

              ::DeveloperMenu.apply_pokemon_ability_override!(self)

            end

            result

          rescue => e

            ::DeveloperMenu.log_error("Ability Override #{method_name}", e) if ::DeveloperMenu.respond_to?(:log_error)

            raise e

          end

        end

        ruby2_keywords(method_name) if respond_to?(:ruby2_keywords, true)

      end



      if ::DeveloperMenu.module_has_method?(self, :setAbility)

        define_method(:setAbility) do |*args|

          begin

            result = defined?(_gm_orig_setAbility_dev) ? _gm_orig_setAbility_dev(*args) : nil

            if ::DeveloperMenu.pokemon_ability_override_active?(self) && !::DeveloperMenu.applying_pokemon_ability_override?(self)

              ::DeveloperMenu.apply_pokemon_ability_override!(self)

            end

            result

          rescue => e

            ::DeveloperMenu.log_error("Ability Override setAbility", e) if ::DeveloperMenu.respond_to?(:log_error)

            raise e

          end

        end

        ruby2_keywords(:setAbility) if respond_to?(:ruby2_keywords, true)

      end



      if ::DeveloperMenu.module_has_method?(self, :calc_stats)

        define_method(:calc_stats) do |*args|

          begin

            result = defined?(_gm_orig_calc_stats_dev) ? _gm_orig_calc_stats_dev(*args) : nil

            if ::DeveloperMenu.pokemon_ability_override_active?(self) && !::DeveloperMenu.applying_pokemon_ability_override?(self)

              ::DeveloperMenu.apply_pokemon_ability_override!(self)

            end

            result

          rescue => e

            ::DeveloperMenu.log_error("Ability Override calc_stats", e) if ::DeveloperMenu.respond_to?(:log_error)

            raise e

          end

        end

        ruby2_keywords(:calc_stats) if respond_to?(:ruby2_keywords, true)

      end



      if ::DeveloperMenu.module_has_method?(self, :calcStats)

        define_method(:calcStats) do |*args|

          begin

            result = defined?(_gm_orig_calcStats_dev) ? _gm_orig_calcStats_dev(*args) : nil

            if ::DeveloperMenu.pokemon_ability_override_active?(self) && !::DeveloperMenu.applying_pokemon_ability_override?(self)

              ::DeveloperMenu.apply_pokemon_ability_override!(self)

            end

            result

          rescue => e

            ::DeveloperMenu.log_error("Ability Override calcStats", e) if ::DeveloperMenu.respond_to?(:log_error)

            raise e

          end

        end

        ruby2_keywords(:calcStats) if respond_to?(:ruby2_keywords, true)

      end



      if ::DeveloperMenu.module_has_method?(self, :setForm)

        define_method(:setForm) do |*args|

          begin

            result = defined?(_gm_orig_setForm_dev) ? _gm_orig_setForm_dev(*args) : nil

            if ::DeveloperMenu.pokemon_ability_override_active?(self) && !::DeveloperMenu.applying_pokemon_ability_override?(self)

              ::DeveloperMenu.apply_pokemon_ability_override!(self)

            end

            result

          rescue => e

            ::DeveloperMenu.log_error("Ability Override setForm", e) if ::DeveloperMenu.respond_to?(:log_error)

            raise e

          end

        end

        ruby2_keywords(:setForm) if respond_to?(:ruby2_keywords, true)

      end



      if ::DeveloperMenu.module_has_method?(self, :form=)

        define_method(:form=) do |value|

          begin

            result = defined?(_gm_orig_form_writer_dev) ? _gm_orig_form_writer_dev(value) : value

            if ::DeveloperMenu.pokemon_ability_override_active?(self) && !::DeveloperMenu.applying_pokemon_ability_override?(self)

              ::DeveloperMenu.apply_pokemon_ability_override!(self)

            end

            result

          rescue => e

            ::DeveloperMenu.log_error("Ability Override form=", e) if ::DeveloperMenu.respond_to?(:log_error)

            raise e

          end

        end

      end



      if ::DeveloperMenu.module_has_method?(self, :species=)

        define_method(:species=) do |value|

          begin

            result = defined?(_gm_orig_species_writer_dev) ? _gm_orig_species_writer_dev(value) : value

            if ::DeveloperMenu.pokemon_ability_override_active?(self) && !::DeveloperMenu.applying_pokemon_ability_override?(self)

              ::DeveloperMenu.apply_pokemon_ability_override!(self)

            end

            result

          rescue => e

            ::DeveloperMenu.log_error("Ability Override species=", e) if ::DeveloperMenu.respond_to?(:log_error)

            raise e

          end

        end

      end

    end

    true

  rescue => e

    log_error("Patch Ability Override Class #{klass}", e)

    false

  end



  def patch_battler_ability_override_class!(klass)

    return false unless klass

    return true if klass.instance_variable_get(:@pokedebug_battler_ability_patched)

    klass.instance_variable_set(:@pokedebug_battler_ability_patched, true)

    {

      :pbInitialize => :_gm_orig_battler_pbInitialize_dev,

      :pbInitPokemon => :_gm_orig_battler_pbInitPokemon_dev,

      :pbResetForm => :_gm_orig_battler_pbResetForm_dev,

      :resetForm => :_gm_orig_battler_resetForm_dev,

      :pbMegaEvolve => :_gm_orig_battler_pbMegaEvolve_dev,

      :megaEvolve => :_gm_orig_battler_megaEvolve_dev,

      :mega_evolve => :_gm_orig_battler_mega_evolve_dev,

      :makeMega => :_gm_orig_battler_makeMega_dev,

      :make_mega => :_gm_orig_battler_make_mega_dev,

      :setForm => :_gm_orig_battler_setForm_dev,

      :form= => :_gm_orig_battler_form_writer_dev,

      :ability= => :_gm_orig_battler_ability_writer_dev,

      :ability_id= => :_gm_orig_battler_ability_id_writer_dev

    }.each do |method_name, alias_name|

      make_alias(alias_name, method_name, klass)

    end



    klass.class_eval do

      [

        [:pbInitialize, :_gm_orig_battler_pbInitialize_dev],

        [:pbInitPokemon, :_gm_orig_battler_pbInitPokemon_dev],

        [:pbResetForm, :_gm_orig_battler_pbResetForm_dev],

        [:resetForm, :_gm_orig_battler_resetForm_dev],

        [:pbMegaEvolve, :_gm_orig_battler_pbMegaEvolve_dev],

        [:megaEvolve, :_gm_orig_battler_megaEvolve_dev],

        [:mega_evolve, :_gm_orig_battler_mega_evolve_dev],

        [:makeMega, :_gm_orig_battler_makeMega_dev],

        [:make_mega, :_gm_orig_battler_make_mega_dev],

        [:setForm, :_gm_orig_battler_setForm_dev],

        [:form=, :_gm_orig_battler_form_writer_dev],

        [:ability=, :_gm_orig_battler_ability_writer_dev],

        [:ability_id=, :_gm_orig_battler_ability_id_writer_dev]

      ].each do |method_name, alias_name|

        next unless ::DeveloperMenu.module_has_method?(self, method_name)

        define_method(method_name) do |*args|

          begin

            result = respond_to?(alias_name, true) ? send(alias_name, *args) : nil

            ::DeveloperMenu.reapply_runtime_ability_override!(self)

            result

          rescue => e

            ::DeveloperMenu.log_error("Battler Ability Override #{method_name}", e) if ::DeveloperMenu.respond_to?(:log_error)

            raise e

          end

        end

        ruby2_keywords(method_name) if respond_to?(:ruby2_keywords, true)

      end

    end

    true

  rescue => e

    log_error("Patch Battler Ability Override Class #{klass}", e)

    false

  end



  def patch_battle_ability_and_form_persistence_class!(klass)

    return false unless klass

    return true if klass.instance_variable_get(:@pokedebug_battle_persistence_patched)

    klass.instance_variable_set(:@pokedebug_battle_persistence_patched, true)

    {

      :pbStartBattle => :_gm_orig_battle_pbStartBattle_dev,

      :start_battle => :_gm_orig_battle_start_battle_dev,

      :pbEndOfBattle => :_gm_orig_battle_pbEndOfBattle_dev,

      :end_of_battle => :_gm_orig_battle_end_of_battle_dev,

      :pbBattleEnd => :_gm_orig_battle_pbBattleEnd_dev,

      :pbEndBattle => :_gm_orig_battle_pbEndBattle_dev,

      :pbAbort => :_gm_orig_battle_pbAbort_dev,

      :pbEndOfBattlePrimitive => :_gm_orig_battle_pbEndOfBattlePrimitive_dev,

      :pbEndPrimitive => :_gm_orig_battle_pbEndPrimitive_dev

    }.each do |method_name, alias_name|

      make_alias(alias_name, method_name, klass)

    end



    klass.class_eval do

      [

        [:pbStartBattle, :_gm_orig_battle_pbStartBattle_dev],

        [:start_battle, :_gm_orig_battle_start_battle_dev],

        [:pbEndOfBattle, :_gm_orig_battle_pbEndOfBattle_dev],

        [:end_of_battle, :_gm_orig_battle_end_of_battle_dev],

        [:pbBattleEnd, :_gm_orig_battle_pbBattleEnd_dev],

        [:pbEndBattle, :_gm_orig_battle_pbEndBattle_dev],

        [:pbAbort, :_gm_orig_battle_pbAbort_dev],

        [:pbEndOfBattlePrimitive, :_gm_orig_battle_pbEndOfBattlePrimitive_dev],

        [:pbEndPrimitive, :_gm_orig_battle_pbEndPrimitive_dev]

      ].each do |method_name, alias_name|

        next unless ::DeveloperMenu.module_has_method?(self, method_name)

        define_method(method_name) do |*args|

          begin

            if method_name.to_s.downcase.include?("start")

              ::DeveloperMenu.apply_ability_override_patches!

              ::DeveloperMenu.ensure_pokemon_form_overrides_persistence!

              ::DeveloperMenu.ensure_pokemon_ability_overrides_persistence!

            end

            result = respond_to?(alias_name, true) ? send(alias_name, *args) : nil

            ::DeveloperMenu.ensure_pokemon_form_overrides_persistence!

            ::DeveloperMenu.ensure_pokemon_ability_overrides_persistence!

            result

          rescue => e

            ::DeveloperMenu.log_error("Battle End Persistence #{method_name}", e) if ::DeveloperMenu.respond_to?(:log_error)

            raise e

          end

        end

        ruby2_keywords(method_name) if respond_to?(:ruby2_keywords, true)

      end

    end

    true

  rescue => e

    log_error("Patch Battle Persistence Class #{klass}", e)

    false

  end



  def apply_no_battles_patches!

    if defined?(BattleCreationHelperMethods)

      helper = BattleCreationHelperMethods

      patch_no_battle_singleton_method_dynamic!(helper, :skip_battle?, :wild) do

        original_method = "_gm_orig_skip_battle?_singleton_dev_#{helper.object_id}".to_sym

        ::DeveloperMenu.no_wild_battles_active? || ::DeveloperMenu.no_trainer_battles_active? || send(original_method)

      end

      patch_no_battle_singleton_method_dynamic!(helper, :skip_battle, :wild) do |*skip_args|

        outcome_variable = skip_args.length > 0 ? skip_args[0] : 1

        trainer_battle = skip_args.length > 1 ? skip_args[1] : false

        if trainer_battle

          if ::DeveloperMenu.no_trainer_battles_active?

            ::DeveloperMenu.no_battle_skip_messages!(true, true)

            ::DeveloperMenu.clear_battle_runtime_flags!

            outcome = ::DeveloperMenu.no_battle_result_value(true)

            begin

              pbSet(outcome_variable, outcome) if defined?(pbSet)

            rescue

            end

            outcome

          else

            send(:"_gm_orig_skip_battle_singleton_dev_#{helper.object_id}", outcome_variable, trainer_battle)

          end

        else

          if ::DeveloperMenu.no_wild_battles_active?

            ::DeveloperMenu.no_battle_skip_messages!(false, true)

            ::DeveloperMenu.clear_battle_runtime_flags!

            outcome = ::DeveloperMenu.no_battle_result_value(false)

            begin

              pbSet(outcome_variable, outcome) if defined?(pbSet)

            rescue

            end

            outcome

          else

            send(:"_gm_orig_skip_battle_singleton_dev_#{helper.object_id}", outcome_variable, trainer_battle)

          end

        end

      end

    end



    if defined?(pbWildBattle) && !defined?(_gm_orig_pbWildBattle_dev)

      Object.send(:alias_method, :_gm_orig_pbWildBattle_dev, :pbWildBattle)

      Object.send(:define_method, :pbWildBattle) do |*args|

        return ::DeveloperMenu.core_style_skip_battle!(false) if ::DeveloperMenu.no_wild_battles_active?

        _gm_orig_pbWildBattle_dev(*args)

      end

    end



    if defined?(pbTrainerBattle) && !defined?(_gm_orig_pbTrainerBattle_dev)

      Object.send(:alias_method, :_gm_orig_pbTrainerBattle_dev, :pbTrainerBattle)

      Object.send(:define_method, :pbTrainerBattle) do |*args|

        return ::DeveloperMenu.core_style_skip_battle!(true) if ::DeveloperMenu.no_trainer_battles_active?

        _gm_orig_pbTrainerBattle_dev(*args)

      end

    end



    {

      :pbSingleOrDoubleWildBattle => :_gm_orig_pbSingleOrDoubleWildBattle_dev,

      :pbDoubleWildBattle => :_gm_orig_pbDoubleWildBattle_dev,

      :pbTripleWildBattle => :_gm_orig_pbTripleWildBattle_dev,

      :pbDoubleTrainerBattle => :_gm_orig_pbDoubleTrainerBattle_dev,

      :pbTripleTrainerBattle => :_gm_orig_pbTripleTrainerBattle_dev

    }.each do |method_name, alias_name|

      next unless ::DeveloperMenu.module_has_method?(Object, method_name) || ::DeveloperMenu.module_has_method?(Kernel, method_name)

      next if ::DeveloperMenu.module_has_method?(Object, alias_name) || ::DeveloperMenu.module_has_method?(Kernel, alias_name)

      begin

        Object.send(:alias_method, alias_name, method_name)

        Object.send(:define_method, method_name) do |*args|

          trainer_method = [:pbDoubleTrainerBattle, :pbTripleTrainerBattle].include?(method_name)

          if trainer_method

            return ::DeveloperMenu.core_style_skip_battle!(true) if ::DeveloperMenu.no_trainer_battles_active?

          else

            return ::DeveloperMenu.core_style_skip_battle!(false) if ::DeveloperMenu.no_wild_battles_active?

          end

          send(alias_name, *args)

        end

      rescue => e

        ::DeveloperMenu.log_error("Patch #{method_name}", e) if ::DeveloperMenu.respond_to?(:log_error)

      end

    end



    [

      :pbTrainerBattle,

      :pbDoubleTrainerBattle,

      :pbTripleTrainerBattle,

      :pbSingleTrainerBattle,

      :pbTrainerBattle100

    ].each do |method_name|

      all_module_owners_with_method(method_name).each do |owner|

        patch_no_battle_owner_method_dynamic!(owner, method_name, :trainer)

      end

    end



    [

      :pbWildBattle,

      :pbSingleOrDoubleWildBattle,

      :pbDoubleWildBattle,

      :pbTripleWildBattle

    ].each do |method_name|

      all_module_owners_with_method(method_name).each do |owner|

        patch_no_battle_owner_method_dynamic!(owner, method_name, :wild)

      end

    end



    patch_no_battle_global_method!(:pbBattleOnStepTaken, :_gm_orig_pbBattleOnStepTaken_dev, :wild) { false }

    patch_no_battle_global_method!(:pbEncounter, :_gm_orig_pbEncounter_dev, :wild) { false }

    patch_no_battle_global_method!(:pbEncounteredPokemon, :_gm_orig_pbEncounteredPokemon_dev, :wild) { nil }

    patch_no_battle_global_method!(:pbGenerateWildPokemon, :_gm_orig_pbGenerateWildPokemon_dev, :wild) { nil }

    patch_no_battle_global_method!(:pbRoamingEncounter, :_gm_orig_pbRoamingEncounter_dev, :wild) { false }



    [safe_const_get(Object, :PokemonEncounters), safe_const_get(Object, :EncounterModifier), safe_const_get(Object, :Game_Player)].compact.each do |owner|

      patch_no_battle_owner_method!(owner, :hasEncounter?, :_gm_orig_hasEncounter_dev, :wild) { false }

      patch_no_battle_owner_method!(owner, :has_encounter?, :_gm_orig_has_encounter_dev, :wild) { false }

      patch_no_battle_owner_method!(owner, :encounter_possible_here?, :_gm_orig_encounter_possible_here_dev, :wild) { false }

      patch_no_battle_owner_method!(owner, :encounter_triggered?, :_gm_orig_encounter_triggered_dev, :wild) { false }

      patch_no_battle_owner_method!(owner, :encounterTriggered?, :_gm_orig_encounterTriggered_dev, :wild) { false }

      patch_no_battle_owner_method!(owner, :generateEncounter, :_gm_orig_generateEncounter_dev, :wild) { nil }

      patch_no_battle_owner_method!(owner, :generate_encounter, :_gm_orig_generate_encounter_dev, :wild) { nil }

    end



    if defined?(WildBattle) && WildBattle.respond_to?(:start)

      if ::DeveloperMenu.make_singleton_alias(WildBattle, :_gm_orig_start_dev, :start)

        class << WildBattle

          def start(*args)

            return ::DeveloperMenu.core_style_skip_battle!(false) if ::DeveloperMenu.no_wild_battles_active?

            _gm_orig_start_dev(*args)

          end



          ruby2_keywords(:start) if respond_to?(:ruby2_keywords, true)

        end

      end

    end



    if defined?(WildBattle) && WildBattle.respond_to?(:start_core)

      if ::DeveloperMenu.make_singleton_alias(WildBattle, :_gm_orig_start_core_dev, :start_core)

        class << WildBattle

          def start_core(*args)

            return ::DeveloperMenu.core_style_skip_battle!(false) if ::DeveloperMenu.no_wild_battles_active?

            _gm_orig_start_core_dev(*args)

          end



          ruby2_keywords(:start_core) if respond_to?(:ruby2_keywords, true)

        end

      end

    end



    if defined?(TrainerBattle) && TrainerBattle.respond_to?(:start)

      if ::DeveloperMenu.make_singleton_alias(TrainerBattle, :_gm_orig_start_dev, :start)

        class << TrainerBattle

          def start(*args)

            return ::DeveloperMenu.core_style_skip_battle!(true) if ::DeveloperMenu.no_trainer_battles_active?

            _gm_orig_start_dev(*args)

          end



          ruby2_keywords(:start) if respond_to?(:ruby2_keywords, true)

        end

      end

    end



    if defined?(TrainerBattle) && TrainerBattle.respond_to?(:start_core)

      if ::DeveloperMenu.make_singleton_alias(TrainerBattle, :_gm_orig_start_core_dev, :start_core)

        class << TrainerBattle

          def start_core(*args)

            return ::DeveloperMenu.core_style_skip_battle!(true) if ::DeveloperMenu.no_trainer_battles_active?

            _gm_orig_start_core_dev(*args)

          end



          ruby2_keywords(:start_core) if respond_to?(:ruby2_keywords, true)

        end

      end

    end



    all_named_modules_matching(/TrainerBattle/i, /BattleCreationHelperMethods/i, /Overworld.*Battle/i).each do |owner|

      patch_no_battle_singleton_method_dynamic!(owner, :start, :trainer)

      patch_no_battle_owner_method_dynamic!(owner, :start, :trainer)

      patch_no_battle_owner_method_dynamic!(owner, :pbTrainerBattle, :trainer)

      patch_no_battle_owner_method_dynamic!(owner, :pbDoubleTrainerBattle, :trainer)

      patch_no_battle_owner_method_dynamic!(owner, :pbTripleTrainerBattle, :trainer)

    end



    true

  end



  def apply_ev_gain_patches!

    if defined?(Battle)

      ::DeveloperMenu.make_alias(:_gm_orig_pbGainEVsOne_dev, :pbGainEVsOne, Battle)

      ::DeveloperMenu.make_alias(:_gm_orig_pbGainExp_dev, :pbGainExp, Battle)

      Battle.class_eval do

        def pbGainEVsOne(*args)

          if ::DeveloperMenu.overcap_stats_in_args?(*args)

            return nil

          end

          return _gm_orig_pbGainEVsOne_dev(*args) if defined?(_gm_orig_pbGainEVsOne_dev)

          nil

        rescue ArgumentError => e

          return nil if ::DeveloperMenu.clamp_argument_error?(e)

          ::DeveloperMenu.log_error("Battle EV Gain Compatibility", e)

          nil

        rescue StandardError => e

          return nil if ::DeveloperMenu.clamp_argument_error?(e)

          raise e

        end



        def pbGainExp(*args)

          return _gm_orig_pbGainExp_dev(*args) if defined?(_gm_orig_pbGainExp_dev)

          nil

        rescue ArgumentError => e

          return nil if ::DeveloperMenu.clamp_argument_error?(e)

          ::DeveloperMenu.log_error("Battle Exp Gain Compatibility", e)

          nil

        rescue StandardError => e

          return nil if ::DeveloperMenu.clamp_argument_error?(e)

          raise e

        end



        ruby2_keywords(:pbGainEVsOne) if respond_to?(:ruby2_keywords, true)

        ruby2_keywords(:pbGainExp) if respond_to?(:ruby2_keywords, true)

      end

    end



    if defined?(PokeBattle_Battle)

      ::DeveloperMenu.make_alias(:_gm_orig_pbGainEVsOne_dev, :pbGainEVsOne, PokeBattle_Battle)

      ::DeveloperMenu.make_alias(:_gm_orig_pbGainExp_dev, :pbGainExp, PokeBattle_Battle)

      PokeBattle_Battle.class_eval do

        def pbGainEVsOne(*args)

          if ::DeveloperMenu.overcap_stats_in_args?(*args)

            return nil

          end

          return _gm_orig_pbGainEVsOne_dev(*args) if defined?(_gm_orig_pbGainEVsOne_dev)

          nil

        rescue ArgumentError => e

          return nil if ::DeveloperMenu.clamp_argument_error?(e)

          ::DeveloperMenu.log_error("Legacy Battle EV Gain Compatibility", e)

          nil

        rescue StandardError => e

          return nil if ::DeveloperMenu.clamp_argument_error?(e)

          raise e

        end



        def pbGainExp(*args)

          return _gm_orig_pbGainExp_dev(*args) if defined?(_gm_orig_pbGainExp_dev)

          nil

        rescue ArgumentError => e

          return nil if ::DeveloperMenu.clamp_argument_error?(e)

          ::DeveloperMenu.log_error("Legacy Battle Exp Compatibility", e)

          nil

        rescue StandardError => e

          return nil if ::DeveloperMenu.clamp_argument_error?(e)

          raise e

        end

      end

    end

  end



  def apply_infinite_mega_patches!

    patch_infinite_mega_battle_class!(safe_const_get(Object, :PokeBattle_Battle), "Legacy")

    patch_infinite_mega_battle_class!(safe_const_get(Object, :Battle), "Modern")

    patch_infinite_mega_battler_class!(safe_const_get(Battle, :Battler), "Modern Battler") if defined?(Battle)

    patch_infinite_mega_pokemon_class!(safe_const_get(Object, :Pokemon), "Pokemon")

    patch_infinite_mega_pokemon_class!(safe_const_get(Object, :PokeBattle_Pokemon), "Legacy Pokemon")

    true

  rescue => e

    log_error("Apply Infinite Mega Patches", e)

    false

  end



  def force_infinite_mega_state!(battle, battler_index = nil)

    return false unless battle && battle.respond_to?(:megaEvolution)

    slots = battle.megaEvolution

    return false if slots.nil?

    changed = false

    if slots.is_a?(Array)

      slots.each_with_index do |side, side_index|

        next unless side.is_a?(Array)

        side.each_index do |i|

          next if !battler_index.nil? && battler_index != i && battler_index != [side_index, i]

          side[i] = -1

          changed = true

        end

      end

    elsif slots.is_a?(Hash)

      slots.keys.each do |key|

        slots[key] = -1

        changed = true

      end

    end

    changed

  rescue => e

    log_error("Force Infinite Mega State", e)

    false

  end



  def force_infinite_mega_on_pokemon!(pkmn)

    false

  rescue => e

    log_error("Force Infinite Mega On Pokemon", e)

    false

  end



  def patch_infinite_mega_battle_class!(klass, label)

    return false unless klass

    if make_alias(:_gm_orig_pbHasMegaRing_dev, :pbHasMegaRing?, klass)

      klass.class_eval do

        def pbHasMegaRing?(*args)

          return true if ::DeveloperMenu.inf_mega

          return _gm_orig_pbHasMegaRing_dev(*args) if defined?(_gm_orig_pbHasMegaRing_dev)

          false

        end

        ruby2_keywords(:pbHasMegaRing?) if respond_to?(:ruby2_keywords, true)

      end

    end



    if make_alias(:_gm_orig_pbCanMegaEvolve_dev, :pbCanMegaEvolve?, klass)

      klass.class_eval do

        def pbCanMegaEvolve?(*args)

          if ::DeveloperMenu.inf_mega

            begin

              battler_index = args.length > 1 ? args[1] : (args.length > 0 ? args[0] : nil)

              original_result = defined?(_gm_orig_pbCanMegaEvolve_dev) ? _gm_orig_pbCanMegaEvolve_dev(*args) : false

              return true if original_result

              ::DeveloperMenu.force_infinite_mega_state!(self, battler_index)

              return _gm_orig_pbCanMegaEvolve_dev(*args) if defined?(_gm_orig_pbCanMegaEvolve_dev)

            rescue => e

              ::DeveloperMenu.log_error("Infinite Mega pbCanMegaEvolve?", e) if ::DeveloperMenu.respond_to?(:log_error)

            end

            return false

          end

          return _gm_orig_pbCanMegaEvolve_dev(*args) if defined?(_gm_orig_pbCanMegaEvolve_dev)

          false

        end

        ruby2_keywords(:pbCanMegaEvolve?) if respond_to?(:ruby2_keywords, true)

      end

    end



    if make_alias(:_gm_orig_pbRegisterMegaEvolution_dev, :pbRegisterMegaEvolution, klass)

      klass.class_eval do

        def pbRegisterMegaEvolution(*args)

          if ::DeveloperMenu.inf_mega

            begin

              battler_index = args.length > 1 ? args[1] : (args.length > 0 ? args[0] : nil)

              ::DeveloperMenu.force_infinite_mega_state!(self, battler_index)

            rescue => e

              ::DeveloperMenu.log_error("Infinite Mega pbRegisterMegaEvolution", e) if ::DeveloperMenu.respond_to?(:log_error)

            end

          end

          return _gm_orig_pbRegisterMegaEvolution_dev(*args) if defined?(_gm_orig_pbRegisterMegaEvolution_dev)

          nil

        end

        ruby2_keywords(:pbRegisterMegaEvolution) if respond_to?(:ruby2_keywords, true)

      end

    end



    {

      :pbMegaEvolve => :_gm_orig_pbMegaEvolve_dev,

      :megaEvolve => :_gm_orig_megaEvolve_dev,

      :mega_evolve => :_gm_orig_mega_evolve_dev

    }.each do |method_name, alias_name|

      next unless make_alias(alias_name, method_name, klass)

      klass.class_eval do

        define_method(method_name) do |*args|

          if ::DeveloperMenu.inf_mega

            begin

              battler_index = args.length > 1 ? args[1] : (args.length > 0 ? args[0] : nil)

              ::DeveloperMenu.force_infinite_mega_state!(self, battler_index)

            rescue => e

              ::DeveloperMenu.log_error("Infinite Mega #{method_name}", e) if ::DeveloperMenu.respond_to?(:log_error)

            end

          end

          send(alias_name, *args)

        end

        ruby2_keywords(method_name) if respond_to?(:ruby2_keywords, true)

      end

    end

    true

  rescue => e

    log_error("Patch Infinite Mega Battle #{label}", e)

    false

  end



  def patch_infinite_mega_battler_class!(klass, label)

    true

  rescue => e

    log_error("Patch Infinite Mega Battler #{label}", e)

    false

  end



  def patch_infinite_mega_pokemon_class!(klass, label)

    true

  rescue => e

    log_error("Patch Infinite Mega Pokemon #{label}", e)

    false

  end

end

::DeveloperMenu.apply_runtime_patches!



def pbPokeDebugMenu

  ::DeveloperMenu.open_menu_external

end



def pbPokeDebugMobileMenu

  ::DeveloperMenu.open_menu_external

end



def pbOpenPokeDebugMenu

  ::DeveloperMenu.open_menu_external

end



def pbDeveloperMenu

  ::DeveloperMenu.open_menu_external

end

