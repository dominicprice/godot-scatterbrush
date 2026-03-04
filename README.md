# Godot Scatterbrush

A small addon to paint scenes as nodes onto a scene in a blue noise
pattern. It supports adding multiple different scenes with different
minimum spacing requirements and weightings.

![Screenshot demonstrating a scatterbrushed scene](./screenshot.png)

## Installation

Download this repo, and then copy the `scatterbrush` folder into your
`addons` folder in the root of your project, e.g. if your
`project.godot` file is located at `~/project`, you would do

```sh
# download the repo
git clone https://github.com/dominicprice/godot-scatterbrush

# ensure the addons folder exists
mkdir -p ~/project/addons

# copy the scatterbrush folder into your addons folder
cp -r godot-scatterbrush/addons/scatterbrush ~/project/addons/scatterbrush
```

Then, inside your editor, navigate using the top menu to Project ->
Project settings -> Plugins and then tick the checkbox to enable
Scatterbrush


## Usage

Select the root node in your scene, and then click on the
`ScatterBrush` tab in the bottom dock. Fill in all the options, then
click and drag over your scene when the reticle is visible to paint
nodes onto the scene.

To delete tiles, hold down control and then click and drag over the
region you wish to erase.

To select a tileset based on a tile in your world, hold down Alt
(Option on mac) to enter eyedrop mode, and click on a tile to select
it.

