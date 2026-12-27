class CreateBookings < ActiveRecord::Migration[8.1]
  def change
    create_table :bookings do |t|
      t.references :trainer, null: false, index: false,
                   foreign_key: { to_table: :users, on_delete: :restrict }
      t.references :client, null: false, index: false,
                   foreign_key: { to_table: :users, on_delete: :restrict }
      t.references :created_by, null: false,
                   foreign_key: { to_table: :users, on_delete: :restrict }
      t.datetime :starts_at, precision: 6, null: false
      t.datetime :ends_at, precision: 6, null: false
      t.string :status, limit: 20, null: false, default: "confirmed"
      t.datetime :cancelled_at, precision: 6
      t.references :cancelled_by, null: true,
                   foreign_key: { to_table: :users, on_delete: :restrict }
      t.boolean :late_cancellation, null: false, default: false

      t.timestamps precision: 6
    end

    add_index :bookings, [ :trainer_id, :starts_at ]
    add_index :bookings, [ :trainer_id, :status, :starts_at ]
    add_index :bookings, [ :client_id, :status, :starts_at ]

    add_check_constraint :bookings, "trainer_id <> client_id", name: "bookings_trainer_not_client"
    add_check_constraint :bookings, "status IN ('confirmed', 'cancelled')", name: "bookings_status_check"
    add_check_constraint :bookings, "ends_at = starts_at + interval '60 minutes'", name: "bookings_sixty_minutes"
    add_check_constraint :bookings, "created_by_id IN (trainer_id, client_id)", name: "bookings_created_by_participant"
    add_check_constraint :bookings,
      "cancelled_by_id IS NULL OR cancelled_by_id IN (trainer_id, client_id)",
      name: "bookings_cancelled_by_participant"
    add_check_constraint :bookings,
      "status <> 'confirmed' OR (cancelled_at IS NULL AND cancelled_by_id IS NULL AND late_cancellation = false)",
      name: "bookings_confirmed_state"
    add_check_constraint :bookings,
      "status <> 'cancelled' OR (cancelled_at IS NOT NULL AND cancelled_by_id IS NOT NULL)",
      name: "bookings_cancelled_state"
    add_check_constraint :bookings,
      "late_cancellation = false OR (status = 'cancelled' AND cancelled_by_id = client_id)",
      name: "bookings_late_cancellation_state"

    reversible do |dir|
      dir.up do
        execute <<~SQL
          ALTER TABLE bookings ADD CONSTRAINT bookings_no_overlap
            EXCLUDE USING gist (
              trainer_id WITH =,
              tsrange(starts_at, ends_at, '[)') WITH &&
            ) WHERE (status = 'confirmed');
        SQL
      end
      dir.down do
        execute "ALTER TABLE bookings DROP CONSTRAINT bookings_no_overlap"
      end
    end
  end
end
