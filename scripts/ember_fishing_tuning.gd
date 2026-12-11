extends Resource
## Defaults shared by the island, authored spots and the developer controls.

@export_group("Поклёвка")
@export_range(0.1, 120.0, 0.1) var wait_min := 8.0
@export_range(0.1, 120.0, 0.1) var wait_max := 20.0
@export_range(0.2, 5.0, 0.05) var hook_window := 1.2

@export_group("Вываживание")
@export_range(0.2, 3.0, 0.05) var fish_speed := 1.0
@export_range(1.0, 2.4, 0.05) var fish_run_gain := 1.65
@export_range(0.0, 3.0, 0.05) var burst_force := 1.0
@export_range(0.2, 3.0, 0.05) var burst_rate := 1.0
@export_range(0.2, 8.0, 0.05) var effort_speed := 1.86
@export_range(0.08, 0.9, 0.01) var control_half_width := 0.27
@export_range(0.01, 0.5, 0.005) var fatigue_rate := 0.105
@export_range(0.0, 1.0, 0.01) var damage_rate := 0.24
@export_range(0.0, 3.0, 0.05) var error_grace := 0.60

@export_group("Снасть")
@export_range(0.5, 5.0, 0.05) var rod_length := 1.84
@export_range(0.0, 1.0, 0.01) var rod_flex := 0.42
@export_range(0.0, 1.0, 0.01) var rod_fish_pull := 0.55
@export_range(0.0, 24.0, 0.5) var float_pull_response := 15.0
@export_range(0.0, 1.0, 0.01) var line_slack := 0.44
@export_range(0.05, 2.0, 0.01) var drift_limit := 0.94
@export_range(0.02, 0.3, 0.005) var float_radius := 0.062
@export_range(0.05, 0.95, 0.01) var float_density := 0.40
@export_range(0.2, 4.0, 0.05) var float_current_drag := 2.35
@export_range(1.0, 14.0, 0.25) var cast_range := 7.5
