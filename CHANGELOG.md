# [3.2.0](https://github.com/LiquidLogicLabs/git-action-ca-certificate-import/compare/v3.1.1...v3.2.0) (2026-11-29)


### Bug Fixes

* **install:** harden certificate input handling from code review ([95039a2](https://github.com/LiquidLogicLabs/git-action-ca-certificate-import/commit/95039a2c08be2c094364257fca73e63ca1a35667))



## [3.1.1](https://github.com/LiquidLogicLabs/git-action-ca-certificate-import/compare/v3.1.0...v3.1.1) (2026-10-13)


### Bug Fixes

* **buildkit:** write buildkit-runtime in BuildKit's schema ([4933867](https://github.com/LiquidLogicLabs/git-action-ca-certificate-import/commit/4933867e796bb23836d5259beacb38b6289665ca))



# [3.1.0](https://github.com/LiquidLogicLabs/git-action-ca-certificate-import/compare/v3.0.7...v3.1.0) (2026-10-13)


### Bug Fixes

* **release-notes:** categorise revert commits under Maintenance ([9a9744b](https://github.com/LiquidLogicLabs/git-action-ca-certificate-import/commit/9a9744b33e08ebe43fe8fa1b96f73bd7b51ddd03))
* **release-notes:** categorise the changelog by conventional-commit type ([4b4ecad](https://github.com/LiquidLogicLabs/git-action-ca-certificate-import/commit/4b4ecad3178cd07747c5a7460cc72a93d73c73cb))
* **release-notes:** drop the dead PR_LIST placeholder ([0779f0e](https://github.com/LiquidLogicLabs/git-action-ca-certificate-import/commit/0779f0e6c9f2073746c997ccb93d14381e853b53))


### Features

* **bmad:** add the cis module (v0.3.2) ([9010d1c](https://github.com/LiquidLogicLabs/git-action-ca-certificate-import/commit/9010d1c1d45193a89081492476258a7e3be2e56d))
* **buildkit:** generate per-registry CA tables via buildkit-registries ([e46db37](https://github.com/LiquidLogicLabs/git-action-ca-certificate-import/commit/e46db37f89a921e57def83416737dbde9a018e56))



## [3.0.6](https://github.com/LiquidLogicLabs/git-action-ca-certificate-import/compare/v3.0.5...v3.0.6) (2026-09-08)



## [3.0.5](https://github.com/LiquidLogicLabs/git-action-ca-certificate-import/compare/v3.0.4...v3.0.5) (2026-09-04)



## [3.0.4](https://github.com/LiquidLogicLabs/git-action-ca-certificate-import/compare/v3.0.3...v3.0.4) (2026-09-04)


### Bug Fixes

* validate composite inputs before they reach a privileged write or a config file ([1bbbff8](https://github.com/LiquidLogicLabs/git-action-ca-certificate-import/commit/1bbbff8f4ec3f3d6658106e8182a01755d8248aa))



## [3.0.3](https://github.com/LiquidLogicLabs/git-action-ca-certificate-import/compare/v3.0.2...v3.0.3) (2026-07-05)



## [3.0.2](https://github.com/LiquidLogicLabs/git-action-ca-certificate-import/compare/v3.0.1...v3.0.2) (2026-04-21)



# Changelog

All notable changes to this project will be documented in this file. See [Conventional Commits](https://conventionalcommits.org) for commit guidelines.

## [1.1.0](https://github.com/LiquidLogicLabs/git-action-ca-certificate-import/compare/v1.0.9...v1.1.0) (2025-10-17)


### Features

* make BuildKit runtime configuration optional and configurable ([79d9062](https://github.com/LiquidLogicLabs/git-action-ca-certificate-import/commit/79d906233812843cd116176187370e9574955082))

### [1.0.9](https://github.com/LiquidLogicLabs/git-action-ca-certificate-import/compare/v1.0.8...v1.0.9) (2025-10-16)


### Bug Fixes

* remove tag creation from release workflow ([1055a79](https://github.com/LiquidLogicLabs/git-action-ca-certificate-import/commit/1055a79aebf2c6cd53b41880dd7196879e96b43b))

### [1.0.8](https://github.com/LiquidLogicLabs/git-action-ca-certificate-import/compare/v1.0.6...v1.0.8) (2025-10-16)


### Bug Fixes

* correct output name in release job condition ([35e466a](https://github.com/LiquidLogicLabs/git-action-ca-certificate-import/commit/35e466aedb6b0a7aafd1e0979061d8c3b0ddfb1b))
* update GitHub Actions workflow for better compatibility ([04d71ad](https://github.com/LiquidLogicLabs/git-action-ca-certificate-import/commit/04d71ad9a9e8c2258880a5cbcfe8746e8081aa24))

### [1.0.6](https://github.com/LiquidLogicLabs/git-action-ca-certificate-import/compare/v1.0.5...v1.0.6) (2025-10-16)


### Bug Fixes

* update GitHub Actions workflow to use modern release action ([93d3a3c](https://github.com/LiquidLogicLabs/git-action-ca-certificate-import/commit/93d3a3c3974812cb6ee7b6367ef683b1736f5529))

### [1.0.5](https://github.com/LiquidLogicLabs/git-action-ca-certificate-import/compare/v1.0.4...v1.0.5) (2025-10-16)


### Features

* reorganize documentation and update repository references ([60a05c8](https://github.com/LiquidLogicLabs/git-action-ca-certificate-import/commit/60a05c84883fc8e183d57d957fd6ea08edaf39b9))

### [1.0.4](https://github.com/LiquidLogicLabs/git-action-ca-certificate-import/compare/v1.0.3...v1.0.4) (2025-10-15)

### [1.0.3](https://github.com/LiquidLogicLabs/git-action-ca-certificate-import/compare/v1.0.2...v1.0.3) (2025-10-15)

### [1.0.2](https://github.com/LiquidLogicLabs/git-action-ca-certificate-import/compare/v1.0.1...v1.0.2) (2025-10-15)


### Features

* implement unified CI/CD pipeline with tag-based releases ([cd9fadd](https://github.com/LiquidLogicLabs/git-action-ca-certificate-import/commit/cd9fadd2e8538338bcb283bf3d9291d6472a2814))

## [1.0.0] - TBD (Pending First Release)

### Added
- First stable release

[Unreleased]: https://github.com/LiquidLogicLabs/actions/compare/v1.0.0...HEAD
[1.0.0]: https://github.com/LiquidLogicLabs/actions/releases/tag/docker-certificate-v1.0.0
