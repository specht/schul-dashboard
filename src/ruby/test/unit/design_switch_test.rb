require_relative 'test_helper'

# From NEW_DESIGN_FOR_ALL_FROM everyone has the new design, with no way back;
# only admins can still switch it off to compare (include/design_preview.rb).
class DesignSwitchTest < Minitest::Test
    def setup
        skip 'needs the test stack (./test.sh unit)' unless in_test_stack?
        # what design_preview.rb needs when it loads (DEVELOPMENT, Cling):
        # loaded here, else the test depends on which tests ran before it
        Dir.chdir(APP_ROOT) do
            require ENV['DASHBOARD_CREDENTIALS'] || './credentials.rb'
            require_app 'cling'
            require_app 'design_tokens'
            require_app 'include/design_preview'
            require_app 'include/monitor_neu'
        end
        @day = Main::NEW_DESIGN_FOR_ALL_FROM
    end

    def test_before_the_day_the_own_choice
        before = @day - 1
        refute Main.new_design_for_all?(before)
        refute Main.ui_preview_for_account({}, false, before)
        assert Main.ui_preview_for_account({ :ui_preview => true }, false, before)
        refute Main.ui_preview_for_account({ :ui_preview => false }, true, before)
    end

    def test_from_the_day_everyone
        assert Main.new_design_for_all?(@day)
        # never switched on, switched off before: the new design all the same
        assert Main.ui_preview_for_account({}, false, @day)
        assert Main.ui_preview_for_account({ :ui_preview => false, :ui_preview_ts => (@day - 10).to_time.to_i }, false, @day)
        # no way back for anyone but admins
        assert Main.ui_preview_for_account({ :ui_preview => false, :ui_preview_ts => (@day + 1).to_time.to_i }, false, @day + 2)
        refute Main.ui_preview_for_account({ :ui_preview => false, :ui_preview_ts => (@day + 1).to_time.to_i }, true, @day + 2)
        # an admin's switch-off from before doesn't count either
        assert Main.ui_preview_for_account({ :ui_preview => false, :ui_preview_ts => (@day - 1).to_time.to_i }, true, @day)
    end

    # without an account: the login pages by choice before the day, every page from it
    def test_without_an_account
        refute Main.ui_preview_logged_out?(true, false, @day - 1)
        assert Main.ui_preview_logged_out?(true, true, @day - 1)
        refute Main.ui_preview_logged_out?(false, true, @day - 1)
        assert Main.ui_preview_logged_out?(false, false, @day)
        assert Main.ui_preview_logged_out?(true, false, @day)
    end

    # the monitors: before the day the parameter or an account with the new
    # design; from it every screen, the monitor accounts too, »alt« only for admins
    def test_monitors
        refute Main.monitor_neu_without_choice?(nil, true, false, @day - 1) { true }
        assert Main.monitor_neu_without_choice?(nil, false, false, @day - 1) { true }
        refute Main.monitor_neu_without_choice?(nil, false, false, @day - 1) { false }
        refute Main.monitor_neu_without_choice?('alt', false, true, @day - 1) { true }
        assert Main.monitor_neu_without_choice?(nil, true, false, @day) { false }
        assert Main.monitor_neu_without_choice?('alt', true, false, @day) { false }
        refute Main.monitor_neu_without_choice?('alt', false, true, @day) { true }
    end
end
