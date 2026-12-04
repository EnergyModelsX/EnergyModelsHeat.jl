"""
    abstract type StorBoundsType

Supertype describing the shape of a state-of-charge dependent rate bound of a
[`StorBounds`](@ref), that is whether the region it describes is convex.

The subtypes [`ConvexBounds`](@ref) and [`ConcaveBounds`](@ref) are used for dispatching on
the correct formulation of the rate limits. They are identified automatically when
constructing a [`StorBounds`](@ref) and hence not provided by the user.
"""
abstract type StorBoundsType end

"""
    struct ConvexBounds <: StorBoundsType

The bound function is concave, that is its slopes are non-increasing. The region
``\\{(x, y) : 0 ≤ y ≤ f(x)\\}`` is hence convex.

All segment inequalities can in this situation be imposed simultaneously as their
intersection reproduces the bound exactly. No binary variables are required.
"""
struct ConvexBounds <: StorBoundsType end

"""
    struct ConcaveBounds <: StorBoundsType

The bound function is not concave, that is its slopes increase at at least one breakpoint.
The region ``\\{(x, y) : 0 ≤ y ≤ f(x)\\}`` is hence not convex.

The active segment must in this situation be identified through binary variables.
"""
struct ConcaveBounds <: StorBoundsType end

"""
    struct StorBounds{T<:StorBoundsType}

A piecewise linear upper bound on the charge or discharge rate of an
[`AbstractTES`](@ref) as a function of its storage level.

The bound is expressed in **normalized** coordinates. The level ``x`` is given as a fraction
of the installed level capacity and the rate ``y`` as a fraction of the installed charge or
discharge capacity, so both are within ``[0, 1]``. The normalization implies that the bound
remains valid when the capacities are given as `TimeProfile`s that change between strategic
periods.

Segment ``i`` spans the level range ``[levels[i], levels[i+1]]`` and imposes the bound
``y ≤ slopes[i] \\cdot x + intercepts[i]``.

!!! tip "Constructing a `StorBounds`"
    The bounds are in general not constructed directly, but through the functions
    [`ChargeStorBounds`](@ref) and [`DischargeStorBounds`](@ref), which add the breakpoints at
    an empty and a full storage.

# Fields
- **`levels::Vector{Float64}`** are the normalized levels of the breakpoints in strictly
  ascending order. The first value is 0 and the last value is 1.
- **`rates::Vector{Float64}`** are the normalized rates of the breakpoints. All values are
  within ``[0, 1]``.
- **`slopes::Vector{Float64}`** are the slopes of the individual segments.
- **`intercepts::Vector{Float64}`** are the intercepts of the individual segments.
"""
struct StorBounds{T<:StorBoundsType}
    levels::Vector{Float64}
    rates::Vector{Float64}
    slopes::Vector{Float64}
    intercepts::Vector{Float64}

    function StorBounds{T}(
        levels::Vector{Float64},
        rates::Vector{Float64},
        slopes::Vector{Float64},
        intercepts::Vector{Float64},
    ) where {T<:StorBoundsType}
        length(levels) == length(rates) || throw(
            ArgumentError("The fields `levels` and `rates` must be of equal length."),
        )
        length(slopes) == length(intercepts) == length(levels) - 1 || throw(
            ArgumentError(
                "The fields `slopes` and `intercepts` must contain one value per segment.",
            ),
        )
        return new{T}(levels, rates, slopes, intercepts)
    end
end

"""
    StorBounds(levels::AbstractVector{<:Real}, rates::AbstractVector{<:Real}; atol::Real = 1e-9)

Construct a [`StorBounds`](@ref) from a complete set of normalized breakpoints.

The slopes and intercepts of the individual segments are calculated once, so that they do not
have to be recalculated in each operational period when creating the constraints. The
returned type is a `StorBounds{ConvexBounds}` if the slopes are non-increasing within the
absolute tolerance `atol`, and a `StorBounds{ConcaveBounds}` otherwise.

The provided vectors are copied and hence not modified.
"""
function StorBounds(
    levels::AbstractVector{<:Real},
    rates::AbstractVector{<:Real};
    atol::Real = 1e-9,
)
    length(levels) == length(rates) ||
        throw(ArgumentError("The vectors `levels` and `rates` must be of equal length."))
    length(levels) ≥ 2 ||
        throw(ArgumentError("At least two breakpoints are required to form a bound."))

    # `collect` copies the input, so that vectors provided by the user are not modified
    ξ = collect(Float64, levels)
    η = collect(Float64, rates)

    all(ξ[i] < ξ[i+1] for i ∈ 1:(length(ξ)-1)) || throw(
        ArgumentError(
            "The levels of the breakpoints must be strictly ascending, received $(ξ).",
        ),
    )
    isapprox(first(ξ), 0.0; atol) && isapprox(last(ξ), 1.0; atol) || throw(
        ArgumentError(
            "The levels of the breakpoints must span the full range [0, 1], received $(ξ).",
        ),
    )
    all(0.0 ≤ y ≤ 1.0 for y ∈ η) || throw(
        ArgumentError(
            "The rates of the breakpoints are fractions of the installed capacity and must " *
            "hence be within [0, 1], received $(η).",
        ),
    )

    n_seg = length(ξ) - 1
    slopes = Vector{Float64}(undef, n_seg)
    intercepts = Vector{Float64}(undef, n_seg)
    for i ∈ 1:n_seg
        slopes[i] = (η[i+1] - η[i]) / (ξ[i+1] - ξ[i])
        intercepts[i] = η[i] - slopes[i] * ξ[i]
    end

    # The region is convex if and only if the bound function is concave, that is if the
    # slopes are non-increasing. The comparison is made with a tolerance so that a bound that
    # is concave up to round-off is not penalized with binary variables it does not require.
    if all(slopes[i] ≤ slopes[i-1] + atol for i ∈ 2:n_seg)
        return StorBounds{ConvexBounds}(ξ, η, slopes, intercepts)
    else
        return StorBounds{ConcaveBounds}(ξ, η, slopes, intercepts)
    end
end

"""
    add_end_points(levels, rates, rate_empty::Real, rate_full::Real; atol::Real = 1e-9)

Returns copies of `levels` and `rates` extended with the breakpoint `(0, rate_empty)` at an
empty storage and the breakpoint `(1, rate_full)` at a full storage.

A breakpoint is only added if the user did not already provide one at the given level, so
that the resulting bound does not include a segment of zero length.
"""
function add_end_points(
    levels::AbstractVector{<:Real},
    rates::AbstractVector{<:Real},
    rate_empty::Real,
    rate_full::Real;
    atol::Real = 1e-9,
)
    length(levels) == length(rates) || throw(
        ArgumentError(
            "The vectors of the levels and the rates of the breakpoints must be of equal " *
            "length, received $(length(levels)) and $(length(rates)).",
        ),
    )
    isempty(levels) && throw(
        ArgumentError(
            "At least one breakpoint must be provided for describing a level dependent rate.",
        ),
    )

    ξ = collect(Float64, levels)
    η = collect(Float64, rates)

    if !isapprox(first(ξ), 0.0; atol)
        pushfirst!(ξ, 0.0)
        pushfirst!(η, Float64(rate_empty))
    end
    if !isapprox(last(ξ), 1.0; atol)
        push!(ξ, 1.0)
        push!(η, Float64(rate_full))
    end
    return ξ, η
end

"""
    ChargeStorBounds(levels::AbstractVector{<:Real}, rates::AbstractVector{<:Real}; kwargs...)

Construct the [`StorBounds`](@ref) limiting the charge rate of an [`AbstractTES`](@ref) from
the normalized interior breakpoints `levels` and `rates`.

The bound is extended with the full charge rate at an empty storage, ``(0, 1)``, and with a
zero charge rate at a full storage, ``(1, 0)``, unless the user already provides a breakpoint
at the respective level.

# Example
```julia
# A charge rate that is reduced to 60 % of the installed capacity once the storage is half
# full and that declines to zero as the storage fills up
bounds = ChargeStorBounds([0.5], [0.6])
```
"""
ChargeStorBounds(
    levels::AbstractVector{<:Real},
    rates::AbstractVector{<:Real};
    kwargs...,
) = StorBounds(add_end_points(levels, rates, 1.0, 0.0)...; kwargs...)

"""
    DischargeStorBounds(levels::AbstractVector{<:Real}, rates::AbstractVector{<:Real}; kwargs...)

Construct the [`StorBounds`](@ref) limiting the discharge rate of an [`AbstractTES`](@ref)
from the normalized interior breakpoints `levels` and `rates`.

The bound is extended with a zero discharge rate at an empty storage, ``(0, 0)``, and with
the full discharge rate at a full storage, ``(1, 1)``, unless the user already provides a
breakpoint at the respective level.

!!! note "Ascending levels"
    The levels are provided in ascending order, identically to the levels of
    [`ChargeStorBounds`](@ref).

# Example
```julia
# A discharge rate that reaches 80 % of the installed capacity at a half full storage and
# that declines to zero as the storage empties
bounds = DischargeStorBounds([0.5], [0.8])
```
"""
DischargeStorBounds(
    levels::AbstractVector{<:Real},
    rates::AbstractVector{<:Real};
    kwargs...,
) = StorBounds(add_end_points(levels, rates, 0.0, 1.0)...; kwargs...)

"""
    level_points(bounds::StorBounds)
    level_points(bounds::StorBounds, i)

Returns the normalized levels of the breakpoints of `bounds` or the level of breakpoint `i`.
"""
level_points(bounds::StorBounds) = bounds.levels
level_points(bounds::StorBounds, i) = bounds.levels[i]

"""
    rate_points(bounds::StorBounds)
    rate_points(bounds::StorBounds, i)

Returns the normalized rates of the breakpoints of `bounds` or the rate of breakpoint `i`.
"""
rate_points(bounds::StorBounds) = bounds.rates
rate_points(bounds::StorBounds, i) = bounds.rates[i]

"""
    slopes(bounds::StorBounds)
    slopes(bounds::StorBounds, i)

Returns the slopes of all segments of `bounds` or the slope of segment `i`.
"""
slopes(bounds::StorBounds) = bounds.slopes
slopes(bounds::StorBounds, i) = bounds.slopes[i]

"""
    intercepts(bounds::StorBounds)
    intercepts(bounds::StorBounds, i)

Returns the intercepts of all segments of `bounds` or the intercept of segment `i`.
"""
intercepts(bounds::StorBounds) = bounds.intercepts
intercepts(bounds::StorBounds, i) = bounds.intercepts[i]

"""
    number_segments(bounds::StorBounds)

Returns the number of linear segments of `bounds`.
"""
number_segments(bounds::StorBounds) = length(bounds.slopes)

"""
    number_bin(bounds::StorBounds)

Returns the number of binary variables required for describing `bounds` in an optimization
problem.

A `StorBounds{ConvexBounds}` does not require binary variables as the intersection of its
segment inequalities reproduces the bound exactly, while a `StorBounds{ConcaveBounds}`
requires one binary variable per segment for identifying the active segment.
"""
number_bin(bounds::StorBounds{ConvexBounds}) = 0
number_bin(bounds::StorBounds{ConcaveBounds}) = number_segments(bounds)

"""
    bound_value(bounds::StorBounds, x::Real)

Returns the normalized rate bound of `bounds` at the normalized level `x`.
"""
function bound_value(bounds::StorBounds, x::Real)
    i = clamp(searchsortedlast(level_points(bounds), x), 1, number_segments(bounds))
    return slopes(bounds, i) * x + intercepts(bounds, i)
end
