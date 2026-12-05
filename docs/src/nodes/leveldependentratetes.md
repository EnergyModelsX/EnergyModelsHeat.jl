# [LevelDependentRateTES nodes](@id nodes-LDRTES)

The [`LevelDependentRateTES`](@ref) is the most advanced thermal energy storage node in `EnergyModelsHeat`.
Like [`ThermalEnergyStorage`](@ref) and [`BoundRateTES`](@ref) it behaves mostly like a [`RefStorage`](@extref EnergyModelsBase.RefStorage) with thermal energy losses that are proportional to the storage level, see *[ThermalEnergyStorage nodes](@ref nodes-TES)* for the description of the heat loss.
Its distinguishing feature is that the maximum charge and discharge rates depend on the current state of charge, described by user provided c-rate curves.

This behavior is relevant for storage technologies whose rates are limited by the driving temperature difference.
A stratified water tank, for example, charges more slowly the warmer its lower section already is, and it discharges more slowly the less hot water is left in its upper section.

!!! danger "StorageBehavior for LevelDependentRateTES"
    [`LevelDependentRateTES`](@ref) nodes can only utilize [`Cyclic`](@extref EnergyModelsBase.Cyclic) storage behaviors.
    When using `RepresentativePeriods`, this is furthermore reduced to [`CyclicRepresentative`](@extref EnergyModelsBase.CyclicRepresentative).
    The reason for this limitation is that we have not yet implemented heat losses over a representative period.

!!! warning "Using investments"
    [`LevelDependentRateTES`](@ref) nodes cannot utilize investments.
    The rate limits scale the storage level with the ratio of the installed rate and level capacities.
    If these capacities were variables, the limits would become bilinear, and hence outside the scope of the solvers utilized in the `EnergyModelsX` framework.
    The node can still be used within an [`InvestmentModel`](@extref EnergyModelsBase.InvestmentModel) or a receding horizon model, as long as it does not include [`StorageInvData`](@extref EnergyModelsBase.StorageInvData) itself.
    This is checked through the function `EMB.check_node_data` in the `EnergyModelsInvestments` extension.

## [Introduced type and its fields](@id nodes-LDRTES-fields)

[`LevelDependentRateTES`](@ref) is similar to a [`ThermalEnergyStorage`](@ref), with the addition of state-of-charge dependent limits on the charge and discharge rates.

### [Standard fields](@id nodes-LDRTES-fields-stand)

The standard fields are given as:

- **`id`** :\
  The field `id` is only used for providing a name to the storage.
  This is similar to the approach utilized in `EnergyModelsBase`.

- **`charge::UnionCapacity`** :\
  The charge parameters must include a capacity, as the c-rate curve is expressed as a fraction of it.
  Depending on the chosen type, the charge parameters can in addition include variable and fixed operational expenses.

- **`level::UnionCapacity`** :\
  The level parameters must include a capacity, as the storage level of the c-rate curves is expressed as a fraction of it.
  Depending on the chosen type, the level parameters can in addition include variable and fixed operational expenses.

- **`discharge::UnionCapacity`** :\
  The discharge parameters must include a capacity, as the c-rate curve is expressed as a fraction of it.
  Depending on the chosen type, the discharge parameters can in addition include variable and fixed operational expenses.

  !!! note "Required capacities"
      All three of `charge`, `level`, and `discharge` must provide a capacity, that is they must be a [`StorCap`](@extref EnergyModelsBase.StorCap), [`StorCapOpex`](@extref EnergyModelsBase.StorCapOpex), [`StorCapOpexVar`](@extref EnergyModelsBase.StorCapOpexVar), or [`StorCapOpexFixed`](@extref EnergyModelsBase.StorCapOpexFixed).
      Storage parameters without a capacity cannot be used, as the c-rate curves are normalized against all three capacities.

- **`stor_res::Resource`** :\
  The stored [`Resource`](@extref EnergyModelsBase.Resource).

- **`input::Dict{<:Resource, <:Real}`** and **`output::Dict{<:Resource, <:Real}`** :\
  Both fields describe the `input` and `output` [`Resource`](@extref EnergyModelsBase.Resource)s with their corresponding conversion factors as dictionaries.
  The stored resource must be included in both dictionaries.

- **`data::Vector{<:ExtensionData}`** :\
  An entry for providing additional data to the model.
  It is conditional through usage of a constructor.

### [Additional fields](@id nodes-LDRTES-fields-new)

[`LevelDependentRateTES`](@ref) nodes add the following fields:

- **`heat_loss_factor::Float64`** :\
  The relative heat loss as a fraction (in the range ``[0, 1]``) of the storage level of the previous operational period.

- **`charge_bounds::StorBounds`** and **`discharge_bounds::StorBounds`** :\
  The piecewise linear curves that limit the charge and the discharge rate as a function of the storage level.
  They are constructed through the functions [`ChargeStorBounds`](@ref) and [`DischargeStorBounds`](@ref).

The bounds are expressed in **normalized** coordinates.
The storage level is given as a fraction of the installed level capacity and the rate as a fraction of the installed charge or discharge capacity, so both are within ``[0, 1]``.
The normalization implies that the curves remain meaningful if the installed capacities differ between strategic periods.

The user only provides the interior breakpoints of a curve.
The breakpoints at an empty and at a full storage are added by the constructors, unless the user already provides a breakpoint at the respective level:

| Curve     | At an empty storage | At a full storage |
|:----------|:--------------------|:------------------|
| charge    | the full rate       | a rate of zero    |
| discharge | a rate of zero      | the full rate     |

Both curves therefore bend towards zero at the end at which the storage saturates.
The levels are given in ascending order for both curves.

Consider a storage with an installed level capacity of 100 MWh, a charge capacity of 30 MW, and a discharge capacity of 40 MW:

```julia
# The charge rate is reduced to 20 MW at a level of 10 MWh, and to 10 MW at a level of
# 50 MWh. It declines to zero as the storage fills up.
charge_bounds = ChargeStorBounds([0.1, 0.5], [2 / 3, 1 / 3])

# The discharge rate reaches 15 MW at a level of 25 MWh and the full 40 MW at a level of
# 75 MWh. It declines to zero as the storage empties.
discharge_bounds = DischargeStorBounds([0.25, 0.75], [0.375, 1.0])
```

![Theoretical charge and discharge c-rate curves for the breakpoints above.](crate_curves_example.png)

!!! tip "Visualizing the curves"
    The plot above was produced with the function [`visualize_c_rates`](@ref EnergyModelsHeat.visualize_c_rates), which plots the theoretical (dis-)charge curves for a given node.
    This allows you to check your input before solving a model.
    It is provided through a package extension and becomes available once you run `using Plots`.

The number of breakpoints is not limited.
Their shape however determines whether the model requires binary variables, as outlined in *[Additional variables](@ref nodes-LDRTES-math-var-add)*.

## [Mathematical description](@id nodes-LDRTES-math)

In the following mathematical equations, we use the name for variables and functions used in the model.
Variables are in general represented as

``\texttt{var\_example}[index_1, index_2]``

with square brackets, while functions are represented as

``func\_example(index_1, index_2)``

with paranthesis.

### [Variables](@id nodes-LDRTES-math-var)

#### [Standard variables](@id nodes-LDRTES-math-var-stand)

The [`LevelDependentRateTES`](@ref) utilizes all standard variables from [`RefStorage`](@extref EnergyModelsBase.RefStorage), as described on the page *[Optimization variables](@extref EnergyModelsBase man-opt_var)*:

- [``\texttt{opex\_var}``](@extref EnergyModelsBase man-opt_var-opex)
- [``\texttt{opex\_fixed}``](@extref EnergyModelsBase man-opt_var-opex)
- [``\texttt{stor\_level}``](@extref EnergyModelsBase man-opt_var-cap)
- [``\texttt{stor\_level\_inst}``](@extref EnergyModelsBase man-opt_var-cap)
- [``\texttt{stor\_charge\_use}``](@extref EnergyModelsBase man-opt_var-cap)
- [``\texttt{stor\_charge\_inst}``](@extref EnergyModelsBase man-opt_var-cap)
- [``\texttt{stor\_discharge\_use}``](@extref EnergyModelsBase man-opt_var-cap)
- [``\texttt{stor\_discharge\_inst}``](@extref EnergyModelsBase man-opt_var-cap)
- [``\texttt{flow\_in}``](@extref EnergyModelsBase man-opt_var-flow)
- [``\texttt{flow\_out}``](@extref EnergyModelsBase man-opt_var-flow)
- [``\texttt{stor\_level\_Δ\_op}``](@extref EnergyModelsBase man-opt_var-cap)
- [``\texttt{stor\_level\_Δ\_rp}``](@extref EnergyModelsBase man-opt_var-cap) if the `TimeStruct` includes `RepresentativePeriods`

#### [Additional variables](@id nodes-LDRTES-math-var-add)

Identifying which segment of a c-rate curve applies can require binary variables ``z_i``, where ``z_i`` is 1 if segment ``i`` of the curve is the active one in operational period ``t``, and 0 otherwise.
These variables are created directly within the constraint function for each node and operational period, as their number depends on the curve of the individual node.
They are hence not registered with a name in the model.

Whether these variables are required follows from the shape of the curve.
A curve whose slopes are non-increasing describes a convex region.
Its segment inequalities are then valid over the full range of the storage level, and imposing all of them simultaneously reproduces the curve exactly.
Such a curve is identified as a `StorBounds{ConvexBounds}` and requires **no** binary variables at all.

A curve whose slopes increase at one of its breakpoints describes a region that is not convex.
It is identified as a `StorBounds{ConcaveBounds}` and requires one binary variable per segment.

!!! tip "Avoiding binary variables"
    A c-rate curve that declines ever more steeply as the storage saturates is convex and hence solved as a linear problem.
    This is the shape of most physical (dis-)charge curves.
    It is worth checking the type of the constructed bounds, as avoiding the binary variables can reduce the solution time considerably.
    This is particularly relevant for long time horizons, as the number of binary variables grows with the number of operational periods.

### [Constraints](@id nodes-LDRTES-math-con)

The following sections omit the direct inclusion of the vector of [`LevelDependentRateTES`](@ref) nodes.
Instead, it is implicitly assumed that the constraints are valid ``\forall n ∈ N^{LevelDependentRateTES}``.
In addition, all constraints are valid ``\forall t \in T`` (that is in all operational periods) or ``\forall t_{inv} \in T^{Inv}`` (that is in all strategic periods).

#### [Standard constraints](@id nodes-LDRTES-math-con-stand)

[`LevelDependentRateTES`](@ref) nodes utilize in general the standard constraints described in *[Constraint functions for `Storage` nodes](@extref EnergyModelsBase nodes-storage-math-con)*.

- `constraints_capacity`:

  ```math
  \begin{aligned}
  \texttt{stor\_level}[n, t] & ≤ \texttt{stor\_level\_inst}[n, t] \\
  \texttt{stor\_charge\_use}[n, t] & ≤ \texttt{stor\_charge\_inst}[n, t] \\
  \texttt{stor\_discharge\_use}[n, t] & ≤ \texttt{stor\_discharge\_inst}[n, t]
  \end{aligned}
  ```

- `constraints_capacity_installed`:

  ```math
  \begin{aligned}
  \texttt{stor\_level\_inst}[n, t] & = capacity(level(n), t) \\
  \texttt{stor\_charge\_inst}[n, t] & = capacity(charge(n), t) \\
  \texttt{stor\_discharge\_inst}[n, t] & = capacity(discharge(n), t)
  \end{aligned}
  ```

- `constraints_flow_in`, `constraints_flow_out`, `constraints_opex_fixed`, `constraints_opex_var`, and `constraints_ext_data`:\
  These constraints correspond to the standard constraints of a [`RefStorage`](@extref EnergyModelsBase.RefStorage), described in *[Constraint functions for `Storage` nodes](@extref EnergyModelsBase nodes-storage-math-con)*.

- `constraints_level`:\
  The level constraints include the heat loss, identically to the other thermal energy storage nodes.
  They are described in *[Level constraints](@ref nodes-TES-math-con-level)*.

#### [Additional constraints](@id nodes-LDRTES-math-con-add)

The state-of-charge dependent rate limits are created within a new method for the function `constraints_rate_bounds`, which is called from the lowest level iterator of [`constraints_level_iterate`](@ref EnergyModelsBase.constraints_level_iterate).

The limits are evaluated at the storage level of the previous operational period, denoted ``\texttt{stor\_level}[n, t_{prev}]`` below.
Creating them together with the storage balance guarantees that both use the identical previous level.
In the first operational period of a substructure the previous level follows from the cyclic constraint of the chosen [`StorageBehavior`](@extref EnergyModelsBase.StorageBehavior), so the rate limits apply in that period as well.

!!! note "The level of the previous period"
    The rate limits are evaluated *before* the heat loss of the current operational period is subtracted.

The charge curve consists of ``K`` segments with slopes ``a_i`` and intercepts ``b_i``, spanning the normalized level ranges ``[\xi_i, \xi_{i+1}]``.
The following uses the abbreviations ``cap^{c} = capacity(charge(n), t)`` and ``cap^{l} = capacity(level(n), t)``.
The constraints of the discharge curve are identical, with ``\texttt{stor\_charge\_use}`` and ``capacity(charge(n), t)`` replaced by their discharge counterparts.

For a `StorBounds{ConvexBounds}`, all segment inequalities are imposed simultaneously:

```math
\texttt{stor\_charge\_use}[n, t] ≤ a_i \times \frac{cap^{c}}{cap^{l}} \times \texttt{stor\_level}[n, t_{prev}] + b_i \times cap^{c}
\qquad \forall i \in \{1, \dots, K\}
```

For a `StorBounds{ConcaveBounds}`, the active segment must be identified.
The previous storage level is split into one auxiliary variable ``lvl\_seg_i`` per segment.
Like the binary variables ``z_i``, these auxiliary variables are created directly within the constraint function.
The auxiliary variable of the active segment equals the previous storage level, while all others are forced to zero:

```math
\begin{aligned}
\sum_{i=1}^{K} z_i & = 1 \\
\sum_{i=1}^{K} lvl\_seg_i & = \texttt{stor\_level}[n, t_{prev}] \\
lvl\_seg_i & ≥ cap^{l} \times \xi_i \times z_i \\
lvl\_seg_i & ≤ cap^{l} \times \xi_{i+1} \times z_i \\
\texttt{stor\_charge\_use}[n, t] & ≤ \sum_{i=1}^{K} \left( a_i \times \frac{cap^{c}}{cap^{l}} \times lvl\_seg_i + b_i \times cap^{c} \times z_i \right)
\end{aligned}
```

This formulation avoids the introduction of big ``M`` constants, and its linear relaxation is the convex hull of the individual segments.
