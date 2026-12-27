# Runs a block inside a savepoint so that an expected database error does not
# abort the surrounding test transaction, and several can be checked in one example.
module DatabaseErrors
  def in_savepoint
    ActiveRecord::Base.transaction(requires_new: true) { yield }
  end

  def reject_with(error_class, pattern, &block)
    expect { in_savepoint(&block) }.to raise_error(error_class, pattern)
  end

  def violate_constraint(name, &block)
    reject_with(ActiveRecord::StatementInvalid, /#{name}/, &block)
  end
end

RSpec.configure { |config| config.include DatabaseErrors }
