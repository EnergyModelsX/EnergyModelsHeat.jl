# Release Notes

## Version 0.2.3 (2026-12-13)

### `EnergyModelsInputs` extension

* Added the extension `EMInpExt` for reading `ResourceHeat`, `HeatPump`, `ThermalEnergyStorage`, `BoundRateTES`, and `DHPipe` from input files of `EnergyModelsInputs` and writing them (requires `EnergyModelsInputs` v0.9), moved from `EnergyModelsInputs`.
* The heat loss factor of a `BoundRateTES` is written to input files.
* Added `HeatExchanger` and `DirectHeatUpgrade` to the extension.

## Version 0.2.2 (2026-12-01)

### Bugfixes

* Added `EMB.link_data` for `DHPipe` so that the investment data in `data` are no longer ignored and investments in a `DHPipe` are possible.
* Raised the compat of `TimeStruct` to 0.9.13, as the checks of `AbstractTES` subtypes use `has_repr_periods`.

### Documentation

* Updated the docstrings of the thermal energy storages, heat exchangers, and `DHPipe`, and documented the heat exchanger assumptions in the public library.
* Corrected the level balance of the thermal energy storages, the flows of the `HeatExchanger`, and the loss of the `DHPipe` in the documentation.
* Removed the page on the removed bioCHP model, the empty `reference/api.md`, and the historic note on `EnergyModelsGUI` versions in the README.
* Fixed the reference to the tests in the how-to on simple conversion and the duplicated anchors in the internal library.
* Switched to MathJax 3 for numbered equation references and renamed the background page to `heat_integration.md`.

### Tests

* Restructured the test set with one file and a single `@testitem` per element or abstract supertype.
* Each file has the testsets *Check functions*, *Utility functions*, *Constructor methods*, and *Constraint implementation* with a case builder and expected values derived by hand.
* Added the shared helper file `test/utils.jl` with the `@testsnippet` `TestUtils` (`TEST_ATOL`, `OPTIMIZER`, `≲`, `≳`, and `element_optimize`).
* Bugs and missing checks found by the new tests are tested in their current behavior and marked with `FIXME`.
* The examples are run in a separate process using only the environment of the `examples` folder, so that a missing dependency of an example fails the tests and the active environment of the test session is not changed.

### Other changes

* Added checks for `AbstractHeatExchanger` subtypes, `AbstractTES` subtypes, `HeatPump`, and `DHPipe`.
* Added the accessors `heat_in_resource`, `heat_out_resource`, and `driving_force_resource` for `AbstractHeatExchanger` subtypes.
* Exported `DirectHeatUpgrade`, `EqualMassFlows`, and `DifferentMassFlows`.

## Version 0.2.1 (2026-09-25)

### Bugfix when using `AbstractTES` and `RepresentativePeriods`

* The bug originated in that we did not update `stor_level_Δ_op` although the loss was on the operational level.
* The bug was resolved by including the calculation of `stor_level_Δ_op` into the method `constraints_level_iterate` and provide an empty method for `constraints_level_aux`.
* The test set was also updated to be more flexible compared to the previous version.

## Version 0.2.0 (2026-04-14)

### Breaking changes

* Adjusted to the changes introduced in [`EnergyModelsInvestments` 0.9](https://github.com/EnergyModelsX/EnergyModelsInvestments.jl/releases/tag/v0.9.0) and [`EnergyModelsBase` 0.10](https://github.com/EnergyModelsX/EnergyModelsBase.jl/releases/tag/v0.10.0):
  * Breaking change required as early retirement is now allowed.
  * Early retirement changes the model behavior.
  * No other changes required.

### Other changes

* Minor modifications to documentation.

## Version 0.1.4 (2025-12-17)

* Updated the format of `descriptive_names.yaml` to [`EnergyModelsGUI` v0.6.0](https://github.com/EnergyModelsX/EnergyModelsGUI.jl/releases/tag/v0.6.0).

## Version 0.1.3 (2025-10-20)

### New subtype for thermal energy storage

* Added Abstract type `AbstractTES`.
* Introduced a new `AbstractTES` type `BoundRateTES` including documentation, checks, and tests which sets a maximum bound for charge and discharge capacities in relation to the installed storage level.
* Added discharge capacity to `ThermalEnergyStorage` node with legacy constructors to prevent breaking changes.

### Miscellaneous

* Switched from `Data` to `ExtensionData` as described within [`EnergyModelsBase` v0.9.1](https://github.com/EnergyModelsX/EnergyModelsBase.jl/releases/tag/v0.9.1).
* Removed the folder `submodels` as the CHP model was moved to *[a new repository](https://github.com/iDesignRES/CHP_modelling)*.
* Unified and extended the test structure.
* Included the descriptive names for `EnergyModelsGUI`.

### Fixes

* Minor fixes to the documentation and example comments.
* Fixed one of the constructors for `ThermalEnergyStorage` which was not working.
  This includes as well now a warning if the wrong `StorageBehavior` is utilized.

## Version 0.1.2 (2025-06-10)

### Bugfix

* The function `t_source(n::HeatPump)` did result in an error.
  This was not tested previously and not used in the model.
  New tests are hence included for it.

## Version 0.1.1 (2025-02-10)

* Adjusted to [`EnergyModelsBase` v0.9.0](https://github.com/EnergyModelsX/EnergyModelsBase.jl/releases/tag/v0.9.0):
  * Increased version nubmer for EMB.
  * Model worked without adjustments.
  * Adjustments only required for simple understanding of changes.
* Included updated `DHPipe`:
  * `DHPIpe` now follow a check.
  * The arguments for `create_link` were updated.
* Renaming of test files to be consistent with other packages.

## Version 0.1.0 (2024-12-18)

Initial version of the heat package within the [EnergyModelsX](https://github.com/EnergyModelsX) framework.

### Heat Pump

* Developed a new `HeatPump` node based on `RefNetworkNode`.
* Incorporates constraints on the input flow of a heat source and a driving force (electricity).
* The underlying COP calculation is based on given profiles for sink and source temperature as well as a Carnot efficiency.

### Thermal Energy Storage

* Developed a `ThermalEnergyStorage` node.
* Includes heat losses calculated by a given heat loss factor and the storage level of the previous time period.

### District Heating Pipe

* Developed a new type of link called `DHPipe`.
* Incorporates a constant absolute heat loss between the input and the output of the link based on district heating temperature, ground temperature, pipe lenght and heat loss factor.
* Requires a capacity and allows for investments.

### HeatExchanger nodes

* Developed a `HeatExchanger` node as parametric type.
* The node can be used in combination with `ResourceHeat` for automatic calculation of the achievable energy recovery.
