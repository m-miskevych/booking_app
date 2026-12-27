class CreateAvailabilityRanges < ActiveRecord::Migration[8.1]
  def change
    create_table :availability_ranges do |t|
      t.references :trainer, null: false, index: false,
                   foreign_key: { to_table: :users, on_delete: :restrict }
      t.datetime :starts_at, precision: 6, null: false
      t.datetime :ends_at, precision: 6, null: false

      t.timestamps precision: 6
    end

    add_index :availability_ranges, [ :trainer_id, :starts_at ]
    add_check_constraint :availability_ranges, "ends_at > starts_at", name: "availability_ranges_ends_after_starts"

    reversible do |dir|
      dir.up do
        execute <<~SQL
          ALTER TABLE availability_ranges ADD CONSTRAINT availability_ranges_no_overlap
            EXCLUDE USING gist (
              trainer_id WITH =,
              tsrange(starts_at, ends_at, '[)') WITH &&
            );
        SQL
      end
      dir.down do
        execute "ALTER TABLE availability_ranges DROP CONSTRAINT availability_ranges_no_overlap"
      end
    end
  end
end
