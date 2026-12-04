// Un modificador propio de Modcharting Tools: las notas hacen una ola a medida que se acercan
function initMod(mod)
{
	mod.noteMath = function(noteData, lane, curPos, pf)
	{
		noteData.x += Math.sin(curPos * 0.01 + lane) * 40 * mod.currentValue;
	};
}
