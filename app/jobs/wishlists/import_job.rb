class Wishlists::ImportJob < ApplicationJob
  # Contract: walks the wish list at url and creates every item as a tracked
  # product through Wishlists::Import, then returns void. The URL is the
  # job's whole payload — there is no import record. Safe to run twice:
  # products that already exist are skipped. A list that cannot be read
  # raises Wishlists::Import::Failure (the job fails and the queue records
  # it); a missing selector spec file (Errno::ENOENT) propagates as a
  # programmer error. Not scheduled: enqueued by the controller only.
  def perform(url)
    Wishlists::Import.call(url: url)
  end
end
