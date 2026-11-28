import 'package:flutter/material.dart';

/// Icon for a part category from parts.json.
IconData partCategoryIcon(String category) => switch (category) {
      'Cargo Containers' => Icons.inventory_2_outlined,
      'Cargo Handling' => Icons.precision_manufacturing_outlined,
      'Mooring & Anchoring' => Icons.anchor_outlined,
      'Life-Saving Appliances' => Icons.sailing_outlined,
      'Hull & Structure' => Icons.directions_boat_outlined,
      'Hull Fittings' => Icons.hardware_outlined,
      'Access & Walkways' => Icons.stairs_outlined,
      'Superstructure' => Icons.apartment_outlined,
      'Safety' => Icons.health_and_safety_outlined,
      'Propulsion' => Icons.cyclone_outlined,
      'Engine Room' => Icons.settings_outlined,
      _ => Icons.widgets_outlined,
    };
