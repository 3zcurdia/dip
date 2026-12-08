class CollapsePriceObservationRuns < ActiveRecord::Migration[8.1]
  # One-off cleanup for the run rule (first + last reading per run of one
  # price): deletes the middle readings of every run that predates it, so the
  # stored history matches what record_reading keeps from now on. Irreversible
  # by design — down is a no-op — so copy the database before running it.
  def up
    say "#{PriceObservation.collapse_runs} same-price middle observations deleted"
  end

  def down
    # intentionally empty: the deleted readings cannot be restored
  end
end
