module Mcp
  # Lets one MCP recheck scrape at a time. A recheck holds a web thread for
  # as long as the scrape takes, so parallel ones could occupy every Puma
  # thread. State is per process, which matches the single Puma process Dip
  # deploys; the hourly sweep runs in Solid Queue's own process and is not
  # gated here.
  module RecheckGate
    # Seconds between the end of one scrape and the start of the next, the
    # same pace the hourly sweep keeps.
    MIN_INTERVAL = 5

    @mutex = Mutex.new
    @last_finished_at = nil

    # Contract: runs the block and returns its value when no other recheck is
    # running and MIN_INTERVAL seconds have passed since the last one ended.
    # Otherwise raises Mcp::ToolError at once, without waiting and without
    # running the block. The slot is freed even when the block raises.
    def self.with_slot
      unless @mutex.try_lock
        raise Mcp::ToolError, "Recheck busy: another recheck is running, retry in #{MIN_INTERVAL} seconds"
      end

      begin
        wait = seconds_to_wait
        raise Mcp::ToolError, "Recheck busy: retry in #{wait} seconds" if wait.positive?

        begin
          yield
        ensure
          @last_finished_at = Time.current
        end
      ensure
        @mutex.unlock
      end
    end

    # Contract: forgets the last recheck, so tests start with a free slot.
    def self.reset!
      @last_finished_at = nil
    end

    # Contract: whole seconds left of MIN_INTERVAL, 0 when it has passed. A
    # clock moved backwards counts as passed. Raises nothing.
    def self.seconds_to_wait
      return 0 if @last_finished_at.nil?

      elapsed = Time.current - @last_finished_at
      elapsed.between?(0, MIN_INTERVAL) ? (MIN_INTERVAL - elapsed).ceil : 0
    end
    private_class_method :seconds_to_wait
  end
end
