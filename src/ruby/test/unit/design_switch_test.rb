require_relative 'test_helper'

# Every page has the new design (include/design_preview.rb); the monitors
# too, only an admin can still ask for the old layout (?design=alt).
class DesignSwitchTest < Minitest::Test
    def setup
        skip 'needs the test stack (./test.sh unit)' unless in_test_stack?
        Dir.chdir(APP_ROOT) do
            require ENV['DASHBOARD_CREDENTIALS'] || './credentials.rb'
            require_app 'cling'
            require_app 'design_tokens'
            require_app 'include/design_preview'
            require_app 'include/monitor_neu'
        end
    end

    def test_monitors
        assert Main.monitor_neu_without_choice?(nil, false)
        assert Main.monitor_neu_without_choice?(nil, true)
        assert Main.monitor_neu_without_choice?('alt', false)
        refute Main.monitor_neu_without_choice?('alt', true)
    end
end
